//! A WebSocket on one stream of an HTTP/2 connection (RFC 8441): the
//! client opens it with an extended `CONNECT`, and the frames travel in
//! DATA frames both ways.

use std::io::{self, ErrorKind, Read, Write};
use std::task::{Context, Poll};
use std::time::Instant;

use bytes::{Bytes, BytesMut};
use h2::{Reason, RecvStream, SendStream};
use http::Request;

use super::Turn;
use crate::limits::{SEND_WAIT, WS_READ};
use crate::protocol::response_record::ResponseRecord;
use crate::websocket::{ReadEnd, Sent, Transport, WebSocketState};

/// Whether the request is an extended `CONNECT` that opens a WebSocket.
pub(super) fn opens_websocket<T>(request: &Request<T>) -> bool {
    request.method() == http::Method::CONNECT
        && request
            .extensions()
            .get::<h2::ext::Protocol>()
            .is_some_and(|protocol| protocol.as_str().eq_ignore_ascii_case("websocket"))
}

/// Whether the request asks for the one WebSocket version there is.
pub(super) fn has_known_version<T>(request: &Request<T>) -> bool {
    let mut versions = request
        .headers()
        .get_all(http::header::SEC_WEBSOCKET_VERSION)
        .iter();
    versions.next().is_some_and(|version| version == "13") && versions.next().is_none()
}

/// An open WebSocket and its stream.
pub(super) struct H2WebSocket {
    pub(super) state: WebSocketState,
    recv: RecvStream,
    send: SendStream<Bytes>,
    /// What came from the client and is not read yet.
    unread: Bytes,
    /// Frames the client has no window for yet.
    out: BytesMut,
    /// Since when `out` waits without the client taking any of it.
    stalled_since: Option<Instant>,
    /// The WebSocket is over: end the stream once `out` is sent.
    finished: bool,
    /// The client is too far behind: reset the stream.
    failed: bool,
}

impl H2WebSocket {
    /// The WebSocket `id` on an accepted stream.
    pub(super) fn new(
        id: u64,
        max_message: usize,
        recv: RecvStream,
        send: SendStream<Bytes>,
    ) -> Self {
        let mut state = WebSocketState::new(id, max_message);
        state.go_live(Vec::new());
        Self {
            state,
            recv,
            send,
            unread: Bytes::new(),
            out: BytesMut::new(),
            stalled_since: None,
            finished: false,
            failed: false,
        }
    }

    /// Queues a message or the close from Dart.
    pub(super) fn send(&mut self, record: &ResponseRecord<'_>, turn: &mut Turn<'_>) {
        if self.state.send(record, turn.outbox) == Sent::QueueFull {
            // The close only goes out when no other frame waits.
            self.failed = !self.out.is_empty();
            self.finished = true;
        }
    }

    /// When the WebSocket needs a turn: a ping, the end of a close, or a
    /// client that takes nothing. `sent_at` is when the client last took
    /// bytes of the connection.
    pub(super) fn due(&self, sent_at: Instant) -> Option<Instant> {
        let stalled = self
            .stalled_since
            .map(|since| since.max(sent_at) + SEND_WAIT);
        [stalled, self.state.close_due(), self.state.ping_due]
            .into_iter()
            .flatten()
            .min()
    }

    /// Moves messages both ways as far as it can now. Returns whether the
    /// WebSocket is still open; when not, Dart was told.
    pub(super) fn progress(
        &mut self,
        cx: &mut Context<'_>,
        turn: &mut Turn<'_>,
        sent_at: &mut Instant,
    ) -> bool {
        let open = self.advance(cx, turn, sent_at);
        if !open {
            self.state.tell_closed(turn.outbox);
        }
        open
    }

    fn advance(
        &mut self,
        cx: &mut Context<'_>,
        turn: &mut Turn<'_>,
        sent_at: &mut Instant,
    ) -> bool {
        if self.send.poll_reset(cx).is_ready() {
            return false;
        }
        if self.state.ping_due.is_some_and(|at| at <= turn.now) && !self.state.ping() {
            // The last ping was not answered.
            self.failed = !self.out.is_empty();
            self.finished = true;
        }
        if self.failed || !self.write(cx, turn, sent_at) {
            return self.reset();
        }
        if !self.finished {
            self.state.paused = false;
            let mut io = StreamIo {
                recv: &mut self.recv,
                unread: &mut self.unread,
                out: &mut self.out,
                budget: WS_READ,
                cx,
            };
            match self.state.read_messages(&mut io, turn.outbox, turn.now) {
                // Dart's acknowledgement polls every WebSocket again.
                ReadEnd::Waiting | ReadEnd::DartBehind => {}
                ReadEnd::BudgetSpent => cx.waker().wake_by_ref(),
                ReadEnd::Closed => self.finished = true,
                ReadEnd::Broken => return self.reset(),
            }
            // Pongs, and the answer to a close.
            let waited = !self.out.is_empty();
            if !self.write(cx, turn, sent_at) {
                return self.reset();
            }
            if waited && self.out.is_empty() && self.state.paused {
                // Reading stopped for a client that has caught up.
                cx.waker().wake_by_ref();
            }
        }
        if self.finished && self.out.is_empty() {
            let _ = self.send.send_data(Bytes::new(), true);
            return false;
        }
        // Checked after the last writes, so what they finished counts.
        if self.due(*sent_at).is_some_and(|at| at <= turn.now) {
            return self.reset();
        }
        true
    }

    /// Sends queued messages as far as the client's window allows. Returns
    /// false when the stream is broken.
    fn write(&mut self, cx: &mut Context<'_>, turn: &mut Turn<'_>, sent_at: &mut Instant) -> bool {
        loop {
            let mut io = StreamIo {
                recv: &mut self.recv,
                unread: &mut self.unread,
                out: &mut self.out,
                budget: 0,
                cx,
            };
            self.state.write_messages(&mut io, turn.outbox, turn.now);
            if !self.flush(cx, turn.now, sent_at) {
                return false;
            }
            // Nothing goes out after the close.
            let closing = self.state.closing_since.is_some();
            if closing || !self.out.is_empty() || self.state.queue.is_empty() {
                return true;
            }
        }
    }

    fn flush(&mut self, cx: &mut Context<'_>, now: Instant, sent_at: &mut Instant) -> bool {
        while !self.out.is_empty() {
            self.send.reserve_capacity(self.out.len());
            match self.send.poll_capacity(cx) {
                Poll::Ready(Some(Ok(room))) if room > 0 => {
                    let chunk = self.out.split_to(room.min(self.out.len())).freeze();
                    if self.send.send_data(chunk, false).is_err() {
                        return false;
                    }
                    self.stalled_since = None;
                    *sent_at = now;
                }
                Poll::Ready(Some(Ok(_))) | Poll::Pending => {
                    self.stalled_since.get_or_insert(now);
                    return true;
                }
                Poll::Ready(Some(Err(_)) | None) => return false,
            }
        }
        true
    }

    /// Cuts the stream. Returns false: the WebSocket is not open.
    fn reset(&mut self) -> bool {
        self.send.send_reset(Reason::CANCEL);
        false
    }
}

/// The two directions of the stream, for tungstenite.
struct StreamIo<'a, 'w> {
    recv: &'a mut RecvStream,
    unread: &'a mut Bytes,
    out: &'a mut BytesMut,
    /// Bytes that may still be read this turn.
    budget: usize,
    cx: &'a mut Context<'w>,
}

impl Read for StreamIo<'_, '_> {
    fn read(&mut self, buf: &mut [u8]) -> io::Result<usize> {
        if self.budget == 0 {
            return Err(ErrorKind::WouldBlock.into());
        }
        while self.unread.is_empty() {
            match self.recv.poll_data(self.cx) {
                Poll::Ready(Some(Ok(data))) => *self.unread = data,
                Poll::Ready(Some(Err(_))) => return Err(ErrorKind::ConnectionReset.into()),
                Poll::Ready(None) => return Ok(0),
                Poll::Pending => return Err(ErrorKind::WouldBlock.into()),
            }
        }
        let take = buf.len().min(self.budget).min(self.unread.len());
        buf[..take].copy_from_slice(&self.unread.split_to(take));
        self.budget -= take;
        // Only now may the client send more: one that Dart cannot keep up
        // with has to wait.
        let _ = self.recv.flow_control().release_capacity(take);
        Ok(take)
    }
}

impl Write for StreamIo<'_, '_> {
    fn write(&mut self, buf: &[u8]) -> io::Result<usize> {
        self.out.extend_from_slice(buf);
        Ok(buf.len())
    }

    fn flush(&mut self) -> io::Result<()> {
        Ok(())
    }
}

impl Transport for StreamIo<'_, '_> {
    fn pending(&self) -> usize {
        self.out.len()
    }

    fn budget_spent(&self) -> bool {
        self.budget == 0
    }
}
