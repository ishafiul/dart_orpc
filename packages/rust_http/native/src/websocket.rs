//! WebSocket state, on top of the sync `tungstenite` state machine over a
//! non-blocking transport: a connection of its own over HTTP/1.1
//! ([`SocketIo`]), or one stream of an HTTP/2 connection.

use std::collections::VecDeque;
use std::io::{ErrorKind, Read, Write};
use std::time::{Duration, Instant};

use bytes::Bytes;
use tungstenite::protocol::frame::coding::CloseCode;
use tungstenite::protocol::{CloseFrame, Role, WebSocketConfig, WebSocketContext};
use tungstenite::{Error as WsError, Message, Utf8Bytes};

use crate::limits::{
    CLOSE_WAIT, MAX_TIMEOUT, READ_ROOM, WS_HOLD, WS_MIN_QUEUE, WS_OUT_MAX, WS_SENT_REPORT,
    WS_UNACKED,
};
use crate::link::Link;
use crate::protocol::kinds::{InboundKind, OutboundKind};
use crate::protocol::outbox::Outbox;
use crate::protocol::response_record::ResponseRecord;

/// The WebSocket of an upgraded connection.
pub struct WebSocketState {
    /// The protocol state machine.
    pub context: WebSocketContext,
    /// The id Dart picked.
    pub id: u64,
    /// Max message and frame size.
    pub max_message: usize,
    /// Messages from Dart that tungstenite does not have yet.
    pub queue: VecDeque<Message>,
    /// Bytes in [`Self::queue`].
    pub queued_bytes: usize,
    /// Bytes that left [`Self::queue`] and Dart was not told about.
    pub unreported: usize,
    /// Most bytes [`Self::queue`] may hold before the socket closes with
    /// 1008: the client reads too slowly.
    pub queue_cap: usize,
    /// The `101` is written and frames flow.
    pub live: bool,
    /// The close code and reason for Dart, once known.
    pub close_status: Option<(u16, Vec<u8>)>,
    /// Dart got its one closed record.
    pub told_dart: bool,
    /// When our close frame went out.
    pub closing_since: Option<Instant>,
    /// Frames are not read: Dart or the client is behind.
    pub paused: bool,
    /// Dart wants no more messages: its listener is behind.
    pub held: bool,
    /// Heartbeat interval, when enabled.
    pub ping_interval: Option<Duration>,
    /// Next ping or pong deadline.
    pub ping_due: Option<Instant>,
    /// A ping is outstanding.
    pub awaiting_pong: bool,
}

impl WebSocketState {
    /// A WebSocket that goes live after the `101` is written.
    #[must_use]
    pub fn new(id: u64, max_message: usize) -> Self {
        Self {
            context: WebSocketContext::new(Role::Server, None),
            id,
            max_message,
            queue: VecDeque::new(),
            queued_bytes: 0,
            unreported: 0,
            queue_cap: max_message.saturating_mul(4).max(WS_MIN_QUEUE),
            live: false,
            close_status: None,
            told_dart: false,
            closing_since: None,
            paused: false,
            held: false,
            ping_interval: None,
            ping_due: None,
            awaiting_pong: false,
        }
    }

    /// Lets frames flow. `early` is what the client sent before.
    pub fn go_live(&mut self, early: Vec<u8>) {
        let config = WebSocketConfig::default()
            .max_message_size(Some(self.max_message))
            .max_frame_size(Some(self.max_message))
            .read_buffer_size(READ_ROOM)
            .write_buffer_size(0);
        self.context = WebSocketContext::from_partially_read(early, Role::Server, Some(config));
        self.live = true;
    }

    /// Turns queued messages into frames while `io` has room. Returns
    /// whether a ping or the close started a wait for the client.
    pub fn write_messages(
        &mut self,
        io: &mut impl Transport,
        outbox: &mut Outbox,
        now: Instant,
    ) -> bool {
        let mut timer_started = false;
        while io.pending() < WS_HOLD
            && self.closing_since.is_none()
            && let Some(message) = self.queue.pop_front()
        {
            self.queued_bytes = self.queued_bytes.saturating_sub(message.len());
            if matches!(message, Message::Text(_) | Message::Binary(_)) {
                self.unreported += message.len();
            }
            if let Message::Close(frame) = message {
                let _ = self.context.close(io, frame);
                self.closing_since = Some(now);
                self.clear_queue();
                timer_started = true;
            } else {
                if matches!(message, Message::Ping(_)) {
                    self.awaiting_pong = true;
                    self.ping_due = self.ping_interval.map(|interval| now + interval);
                    timer_started = true;
                }
                let _ = self.context.write(io, message);
            }
        }
        if self.unreported >= WS_SENT_REPORT {
            let sent = std::mem::take(&mut self.unreported) as u64;
            outbox.push(self.id, InboundKind::WebSocketSent, 0, &sent.to_le_bytes());
        }
        timer_started
    }

    /// Reads frames; messages go to Dart.
    pub fn read_messages(
        &mut self,
        io: &mut impl Transport,
        outbox: &mut Outbox,
        now: Instant,
    ) -> ReadEnd {
        loop {
            if self.is_held() {
                self.paused = true;
                return ReadEnd::Waiting;
            }
            if outbox.unacked_websocket_bytes() > WS_UNACKED {
                // Dart is behind: read on after its ack.
                self.paused = true;
                return ReadEnd::DartBehind;
            }
            if io.pending() > WS_OUT_MAX {
                // The client does not read (e.g. pongs): read on once written.
                self.paused = true;
                return ReadEnd::Waiting;
            }
            let code = match self.context.read(io) {
                // Closing: read on for the client's close, but Dart has no
                // room for more messages.
                Ok(Message::Text(_) | Message::Binary(_)) if self.held => continue,
                Ok(Message::Text(text)) => {
                    outbox.push(self.id, InboundKind::WebSocketText, 0, text.as_bytes());
                    continue;
                }
                Ok(Message::Binary(data)) => {
                    outbox.push(self.id, InboundKind::WebSocketBinary, 0, &data);
                    continue;
                }
                // The peer's close, or its answer to ours; tungstenite replies.
                Ok(Message::Close(frame)) => {
                    if self.close_status.is_none() {
                        self.close_status = Some(close_parts(frame));
                    }
                    continue;
                }
                Ok(Message::Pong(data)) if data.is_empty() && self.awaiting_pong => {
                    self.awaiting_pong = false;
                    self.ping_due = self.ping_interval.map(|interval| now + interval);
                    continue;
                }
                Ok(_) => continue, // tungstenite answers pings itself
                Err(WsError::Io(e)) if e.kind() == ErrorKind::WouldBlock => {
                    return if io.budget_spent() {
                        ReadEnd::BudgetSpent
                    } else {
                        ReadEnd::Waiting
                    };
                }
                Err(WsError::Io(e)) if e.kind() == ErrorKind::Interrupted => continue,
                Err(WsError::ConnectionClosed | WsError::AlreadyClosed) => return ReadEnd::Closed,
                Err(WsError::Capacity(_)) => CloseCode::Size,
                Err(WsError::Utf8(_)) => CloseCode::Invalid,
                Err(WsError::Protocol(
                    tungstenite::error::ProtocolError::ResetWithoutClosingHandshake,
                )) => return ReadEnd::Broken,
                Err(WsError::Protocol(_)) => CloseCode::Protocol,
                Err(_) => return ReadEnd::Broken,
            };
            // The client broke the protocol: send `code` and close.
            self.close_status = Some((u16::from(code), Vec::new()));
            let _ = self.context.close(io, close_frame(code));
            return ReadEnd::Closed;
        }
    }

    /// Whether reading waits for Dart. Not once a close is on its way: its
    /// answer comes after what the client already sent.
    #[must_use]
    pub fn is_held(&self) -> bool {
        self.held && self.closing_since.is_none()
    }

    /// Dart's listener is behind, or caught up.
    pub fn hold(&mut self, held: bool, now: Instant) {
        if self.held && !held && self.awaiting_pong {
            // The pong may wait behind what was not read.
            self.ping_due = self.ping_interval.map(|interval| now + interval);
        }
        self.held = held;
    }

    /// Queues a message or the close from Dart.
    pub fn send(&mut self, record: &ResponseRecord<'_>, outbox: &mut Outbox) -> Sent {
        if self.told_dart || self.closing_since.is_some() {
            return Sent::Ignored;
        }
        let message = match record.kind {
            OutboundKind::WebSocketText => match Utf8Bytes::try_from(record.body.to_vec()) {
                Ok(text) => Message::Text(text),
                Err(_) => return Sent::Ignored, // Dart always sends UTF-8
            },
            OutboundKind::WebSocketBinary => Message::Binary(Bytes::copy_from_slice(record.body)),
            _ => Message::Close((record.status != 0).then(|| {
                CloseFrame {
                    code: CloseCode::from(record.status),
                    reason: Utf8Bytes::try_from(record.body.to_vec())
                        .unwrap_or_else(|_| Utf8Bytes::from_static("")),
                }
            })),
        };
        if !matches!(message, Message::Close(_))
            && self.queued_bytes + message.len() > self.queue_cap
        {
            // The client reads too slowly: close with 1008, drop the queue.
            self.clear_queue();
            self.close_status = Some((1008, Vec::new()));
            self.tell_closed(outbox);
            self.queue
                .push_back(Message::Close(close_frame(CloseCode::Policy)));
            return Sent::QueueFull;
        }
        self.queued_bytes += message.len();
        self.queue.push_back(message);
        Sent::Queued
    }

    /// Sets the heartbeat; 0 turns it off.
    pub fn set_ping_interval(&mut self, milliseconds: u64, now: Instant) {
        let interval = Duration::from_millis(milliseconds).min(MAX_TIMEOUT);
        self.ping_interval = (!interval.is_zero()).then_some(interval);
        self.ping_due = self.ping_interval.map(|interval| now + interval);
        self.awaiting_pong = false;
        self.queue
            .retain(|message| !matches!(message, Message::Ping(_)));
    }

    /// The ping time came: queues a ping, or the close when the last one
    /// was not answered. Returns false for the close. While Dart holds the
    /// socket no answer is read, so only a failed write tells that the
    /// client is gone.
    pub fn ping(&mut self) -> bool {
        self.ping_due = None;
        if self.awaiting_pong && !self.held {
            self.clear_queue();
            self.queue
                .push_back(Message::Close(close_frame(CloseCode::Away)));
            return false;
        }
        self.queue.push_front(Message::Ping(Bytes::new()));
        true
    }

    /// When the client's answer to our close is overdue.
    #[must_use]
    pub fn close_due(&self) -> Option<Instant> {
        self.closing_since.map(|since| since + CLOSE_WAIT)
    }

    /// Tells Dart, once, that the socket closed.
    pub fn tell_closed(&mut self, outbox: &mut Outbox) {
        if self.told_dart {
            return;
        }
        self.told_dart = true;
        let (code, reason) = self
            .close_status
            .take()
            .unwrap_or((ABNORMAL_CLOSURE, Vec::new()));
        outbox.push(self.id, InboundKind::WebSocketClosed, code, &reason);
    }

    fn clear_queue(&mut self) {
        self.queue.clear();
        self.queued_bytes = 0;
    }
}

/// What carries the frames of a WebSocket. Writes never wait: they go to a
/// buffer the event loop sends.
pub trait Transport: Read + Write {
    /// Written bytes the client did not take yet.
    fn pending(&self) -> usize;
    /// Whether reads stopped because the share of this turn is used up.
    fn budget_spent(&self) -> bool;
}

/// Why [`WebSocketState::read_messages`] stopped.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ReadEnd {
    /// Nothing more to read now, or the client must read first.
    Waiting,
    /// The share of this turn is used up: read again next turn.
    BudgetSpent,
    /// Dart must acknowledge messages first.
    DartBehind,
    /// The WebSocket is over: close once what is pending is sent.
    Closed,
    /// The transport ended without a close frame.
    Broken,
}

/// What [`WebSocketState::send`] did.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Sent {
    /// The socket is closing.
    Ignored,
    /// The message waits in the queue.
    Queued,
    /// The queue was full: it now holds only a close, and Dart was told.
    QueueFull,
}

/// Reads from the socket and writes to the connection's write buffer, so
/// tungstenite never waits on a write: the event loop writes the buffer.
pub struct SocketIo<'a> {
    /// The socket, plain or with TLS.
    pub link: &'a mut Link,
    /// The write buffer.
    pub out: &'a mut Vec<u8>,
    /// Bytes at the start of `out` that were already sent.
    pub sent: usize,
    /// Bytes it may still read in this turn.
    pub read_budget: usize,
}

impl Read for SocketIo<'_> {
    fn read(&mut self, buf: &mut [u8]) -> std::io::Result<usize> {
        if self.read_budget == 0 {
            // The share of this turn is used up; the caller queues again.
            return Err(ErrorKind::WouldBlock.into());
        }
        let max = buf.len().min(self.read_budget);
        let read = self.link.read(&mut buf[..max])?;
        self.read_budget -= read;
        Ok(read)
    }
}

impl Write for SocketIo<'_> {
    fn write(&mut self, buf: &[u8]) -> std::io::Result<usize> {
        self.out.extend_from_slice(buf);
        Ok(buf.len())
    }

    fn flush(&mut self) -> std::io::Result<()> {
        Ok(())
    }
}

impl Transport for SocketIo<'_> {
    fn pending(&self) -> usize {
        self.out.len() - self.sent
    }

    fn budget_spent(&self) -> bool {
        self.read_budget == 0
    }
}

/// The code and reason of a close frame. No frame is 1005 (no status),
/// like dart:io.
#[must_use]
pub fn close_parts(frame: Option<CloseFrame>) -> (u16, Vec<u8>) {
    frame.map_or((1005, Vec::new()), |frame| {
        (u16::from(frame.code), frame.reason.as_bytes().to_vec())
    })
}

/// A close frame with `code` and no reason.
#[must_use]
pub fn close_frame(code: CloseCode) -> Option<CloseFrame> {
    Some(CloseFrame {
        code,
        reason: Utf8Bytes::from_static(""),
    })
}

/// The close code reported when the TCP connection ended without a close
/// frame.
pub const ABNORMAL_CLOSURE: u16 = 1006;

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn no_close_frame_reports_1005() {
        assert_eq!(close_parts(None), (1005, Vec::new()));
        assert_eq!(close_parts(close_frame(CloseCode::Away)).0, 1001);
    }

    #[test]
    fn the_queue_cap_is_at_least_the_minimum() {
        assert_eq!(WebSocketState::new(1, 8).queue_cap, WS_MIN_QUEUE);
        assert_eq!(WebSocketState::new(1, 1 << 20).queue_cap, 4 << 20);
    }
}
