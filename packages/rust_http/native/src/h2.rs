//! HTTP/2 connections, with the `h2` crate driven by the event loop.
//!
//! A connection becomes HTTP/2 when TLS negotiates `h2`, or when a plain
//! client starts with the HTTP/2 preface (prior knowledge, "h2c"). From
//! then on it lives in [`Http2`], apart from the HTTP/1 connections: h2
//! does the framing, HPACK, flow control and its attack limits, and this
//! module turns each stream into the request records Dart already reads,
//! and Dart's answers back into HTTP/2 responses.
//!
//! There is no async runtime. The loop polls a connection when its socket
//! has an event, when Dart answered one of its streams, or when h2 wakes
//! it; [`H2Io`] reports a full socket as `Pending` and relies on the
//! loop's edge-triggered events to come back.
//!
//! Request ids have [`H2_ID`] set, so answers find their way here. Request
//! bodies are read whole (up to the limit) before Dart gets the request.
//! WebSockets stay on HTTP/1.1.

use std::collections::{HashMap, VecDeque};
use std::future::Future;
use std::io::{self, ErrorKind};
use std::pin::Pin;
use std::sync::{Arc, Mutex, PoisonError};
use std::task::{Context, Poll, Wake, Waker};
use std::time::Instant;

use bytes::Bytes;
use h2::server::{Connection, Handshake, SendResponse};
use h2::{Reason, RecvStream, SendStream};
use http::{HeaderMap, HeaderName, HeaderValue, Method, Request, Response, StatusCode};
use slab::Slab;
use tokio::io::{AsyncRead, AsyncWrite, ReadBuf};

use crate::limits::{Limits, MAX_HEAD, SEND_WAIT};
use crate::link::Link;
use crate::protocol::kinds::{InboundKind, OutboundKind};
use crate::protocol::outbox::Outbox;
use crate::protocol::request_record::{HEAD_LEN, Peer, RecordHead, header_entry_len, write_names};
use crate::protocol::response_record::ResponseRecord;

/// Set in the id of every HTTP/2 request: HTTP/1 ids never have it.
pub const H2_ID: u64 = 1 << 63;

/// The client preface of HTTP/2 (RFC 9113 section 3.4).
pub const PREFACE: &[u8] = b"PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n";

/// Streams a client may have open at once.
const MAX_STREAMS: u32 = 128;

/// Flow-control window of the whole connection, for uploads.
const CONNECTION_WINDOW: u32 = 1 << 20;

/// Rounds of polling one connection in one turn, so a busy connection
/// cannot hold the loop.
const MAX_ROUNDS: usize = 8;

/// The id of stream request `sequence` on HTTP/2 connection `index`.
#[must_use]
pub fn request_id(index: usize, sequence: u32) -> u64 {
    H2_ID | ((index as u64) << 32) | u64::from(sequence)
}

/// Whether `bytes` (what a new connection sent first) is the HTTP/2
/// preface, or a beginning of it that needs more bytes to tell.
#[must_use]
pub fn preface(bytes: &[u8]) -> Preface {
    if bytes.len() >= PREFACE.len() {
        if bytes.starts_with(PREFACE) {
            Preface::Yes
        } else {
            Preface::No
        }
    } else if PREFACE.starts_with(bytes) && !bytes.is_empty() {
        Preface::Partial
    } else {
        Preface::No
    }
}

/// What the first bytes of a connection say about HTTP/2.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Preface {
    /// The HTTP/2 preface.
    Yes,
    /// A beginning of it: wait for more bytes.
    Partial,
    /// Not HTTP/2.
    No,
}

/// The HTTP/2 connections of a loop.
pub struct Http2 {
    connections: Slab<H2Connection>,
    /// Dart stream ids of streamed answers: connection and request sequence.
    streams: HashMap<u64, (usize, u32)>,
    /// Connections to poll.
    ready: Arc<Mutex<Vec<usize>>>,
    sequence: u32,
}

impl Default for Http2 {
    fn default() -> Self {
        Self {
            connections: Slab::new(),
            streams: HashMap::new(),
            ready: Arc::new(Mutex::new(Vec::new())),
            sequence: 0,
        }
    }
}

/// What a turn needs from the loop.
pub struct Turn<'a> {
    /// Records for Dart.
    pub outbox: &'a mut Outbox,
    /// The limits.
    pub limits: &'a Limits,
    /// The `date: ...\r\n` line.
    pub date_line: &'a [u8],
    /// The loop's clock.
    pub now: Instant,
    /// The loop is shutting down gracefully.
    pub draining: bool,
}

impl Http2 {
    /// Open HTTP/2 connections.
    #[must_use]
    pub fn len(&self) -> usize {
        self.connections.len()
    }

    /// Whether no HTTP/2 connection is open.
    #[must_use]
    pub fn is_empty(&self) -> bool {
        self.connections.is_empty()
    }

    /// The index the next connection gets, for its poll token.
    #[must_use]
    pub fn next_index(&self) -> usize {
        self.connections.vacant_key()
    }

    /// Starts serving HTTP/2 on `link`, whose first bytes (`early`) were
    /// already read. It must be registered with the next index's token.
    pub fn add(&mut self, link: Link, early: Vec<u8>, peer: Peer, now: Instant) -> usize {
        let io = H2Io {
            link,
            early,
            early_at: 0,
        };
        let handshake = h2::server::Builder::new()
            .max_concurrent_streams(MAX_STREAMS)
            .max_header_list_size(u32::try_from(MAX_HEAD).unwrap_or(u32::MAX))
            .initial_connection_window_size(CONNECTION_WINDOW)
            .handshake(io);
        let index = self.connections.insert(H2Connection {
            phase: Phase::Handshake(handshake),
            requests: HashMap::new(),
            peer,
            idle_since: now,
            sent_at: now,
            closing_since: None,
        });
        self.mark(index);
        index
    }

    /// Polls `index` on the next turn.
    pub fn mark(&self, index: usize) {
        self.ready
            .lock()
            .unwrap_or_else(PoisonError::into_inner)
            .push(index);
    }

    /// Whether a connection waits to be polled.
    #[must_use]
    pub fn has_work(&self) -> bool {
        !self
            .ready
            .lock()
            .unwrap_or_else(PoisonError::into_inner)
            .is_empty()
    }

    /// Polls the connections that are ready, until none is.
    pub fn drive(&mut self, turn: &mut Turn<'_>) {
        for _ in 0..MAX_ROUNDS {
            let ready: Vec<usize> =
                std::mem::take(&mut *self.ready.lock().unwrap_or_else(PoisonError::into_inner));
            if ready.is_empty() {
                return;
            }
            let mut seen = Vec::with_capacity(ready.len());
            for index in ready {
                if seen.contains(&index) {
                    continue;
                }
                seen.push(index);
                self.drive_one(index, turn);
            }
        }
    }

    fn drive_one(&mut self, index: usize, turn: &mut Turn<'_>) {
        let waker = Waker::from(Arc::new(ConnectionWaker {
            index,
            ready: self.ready.clone(),
        }));
        let mut cx = Context::from_waker(&waker);
        let Some(connection) = self.connections.get_mut(index) else {
            return;
        };
        let open = connection.poll(index, &mut cx, turn, &mut self.sequence, &mut self.streams);
        if !open {
            let connection = self.connections.remove(index);
            connection.gone(index, turn.outbox, &mut self.streams);
        }
    }

    /// Handles an answer for an HTTP/2 request: a whole answer or the
    /// start of a streamed one.
    pub fn answer(&mut self, record: &ResponseRecord<'_>, turn: &mut Turn<'_>) {
        let index = usize::try_from((record.id & !H2_ID) >> 32).unwrap_or(usize::MAX);
        let sequence = (record.id & 0xffff_ffff) as u32;
        let Some(connection) = self.connections.get_mut(index) else {
            Self::refuse_stream(record, turn.outbox);
            return;
        };
        let Some(StreamState::Waiting { respond, head }) = connection.requests.remove(&sequence)
        else {
            Self::refuse_stream(record, turn.outbox);
            return;
        };
        connection.idle_since = turn.now;
        let streamed = record.kind == OutboundKind::StreamStart;
        let dart_stream = if streamed { record.body_word(0) } else { None };
        if record.kind == OutboundKind::WebSocketAccept {
            // WebSockets are HTTP/1.1 only: nothing on this stream upgrades.
            if let Some(ws) = record.body_word(0) {
                turn.outbox
                    .push(ws, InboundKind::WebSocketClosed, 1006, b"");
            }
            let _ = send_head(respond, 400, b"", turn.date_line, Some(0), true);
            self.mark(index);
            return;
        }
        let body: &[u8] = if streamed {
            record.body.get(8..).unwrap_or_default()
        } else {
            record.body
        };
        let no_body = head || matches!(record.status, 204 | 304);
        // Dart already set content-encoding: gzip and leaves the work here.
        // HTTP/1 gzips on the helper thread; HTTP/2 does it inline for now.
        let gzipped;
        let body = if record.gzip() && !streamed && !no_body && !body.is_empty() {
            gzipped = crate::compress::gzip(body);
            &gzipped[..]
        } else {
            body
        };
        let length = (!streamed).then_some(body.len());
        let Ok(send) = send_head(
            respond,
            record.status,
            record.lines,
            turn.date_line,
            length,
            no_body || (!streamed && body.is_empty()),
        ) else {
            if let Some(stream) = dart_stream {
                turn.outbox.push(stream, InboundKind::StreamGone, 0, b"");
            }
            self.mark(index);
            return;
        };
        if no_body {
            if let Some(stream) = dart_stream {
                turn.outbox.push(stream, InboundKind::StreamGone, 0, b"");
            }
        } else if !streamed && body.is_empty() {
            // The head ended the stream.
        } else {
            let mut queue = VecDeque::new();
            if !body.is_empty() {
                queue.push_back(Bytes::copy_from_slice(body));
            }
            if let Some(stream) = dart_stream {
                self.streams.insert(stream, (index, sequence));
            }
            connection.queueing(turn.now);
            connection.requests.insert(
                sequence,
                StreamState::Sending {
                    send,
                    queue,
                    end: (!streamed).then_some(true),
                    dart_stream,
                },
            );
        }
        self.mark(index);
    }

    /// A part, or the end, of the streamed answer `stream`. Returns false
    /// when the stream is not HTTP/2.
    pub fn stream_part(
        &mut self,
        stream: u64,
        data: &[u8],
        end: bool,
        ok: bool,
        now: Instant,
    ) -> bool {
        let Some(&(index, sequence)) = self.streams.get(&stream) else {
            return false;
        };
        let connection = self.connections.get_mut(index);
        if let Some(StreamState::Sending {
            queue, end: ends, ..
        }) = connection.and_then(|connection| {
            connection.queueing(now);
            connection.requests.get_mut(&sequence)
        }) {
            if !data.is_empty() {
                queue.push_back(Bytes::copy_from_slice(data));
            }
            if end {
                *ends = Some(ok);
            }
        }
        if end {
            self.streams.remove(&stream);
        }
        self.mark(index);
        true
    }

    /// Whether `stream` is a streamed answer of an HTTP/2 request.
    #[must_use]
    pub fn has_stream(&self, stream: u64) -> bool {
        self.streams.contains_key(&stream)
    }

    /// Starts a graceful shutdown of every connection: no new streams,
    /// the open ones finish.
    pub fn start_drain(&mut self, now: Instant) {
        let all: Vec<usize> = self.connections.iter().map(|(index, _)| index).collect();
        for index in all {
            self.connections[index].shutdown(now);
            self.mark(index);
        }
    }

    /// Shuts down connections idle for the idle timeout, drops those whose
    /// client did not close after that, and polls those with a stream that
    /// timed out so they end it.
    pub fn expire(&mut self, now: Instant, limits: &Limits) {
        let mut due = Vec::new();
        for (index, connection) in &mut self.connections {
            if connection.due(limits).is_none_or(|at| at > now) {
                continue;
            }
            // No open request, so there is nothing to tell Dart.
            let expired = connection.requests.is_empty() && !connection.shutdown(now);
            due.push((index, expired));
        }
        for (index, expired) in due {
            if expired {
                self.connections.remove(index);
            } else {
                self.mark(index);
            }
        }
    }

    /// When the next connection is due: idle, closing, or a stream timed out.
    #[must_use]
    pub fn next_deadline(&self, limits: &Limits) -> Option<Instant> {
        self.connections
            .iter()
            .filter_map(|(_, c)| c.due(limits))
            .min()
    }

    /// Closes every connection now.
    pub fn stop(&mut self) {
        self.connections.clear();
        self.streams.clear();
    }

    /// An answer for a stream that is gone: tell Dart to stop a stream.
    fn refuse_stream(record: &ResponseRecord<'_>, outbox: &mut Outbox) {
        if record.kind == OutboundKind::StreamStart
            && let Some(stream) = record.body_word(0)
        {
            outbox.push(stream, InboundKind::StreamGone, 0, b"");
        }
    }
}

/// Wakes a connection: h2 calls it when a stream can go on.
struct ConnectionWaker {
    index: usize,
    ready: Arc<Mutex<Vec<usize>>>,
}

impl Wake for ConnectionWaker {
    fn wake(self: Arc<Self>) {
        self.wake_by_ref();
    }

    fn wake_by_ref(self: &Arc<Self>) {
        self.ready
            .lock()
            .unwrap_or_else(PoisonError::into_inner)
            .push(self.index);
    }
}

enum Phase {
    Handshake(Handshake<H2Io, Bytes>),
    Serving(Connection<H2Io, Bytes>),
}

struct H2Connection {
    phase: Phase,
    requests: HashMap<u32, StreamState>,
    peer: Peer,
    /// When the last request finished, for the idle timeout.
    idle_since: Instant,
    /// When the client last took answer bytes, or the first of those that
    /// wait for it came. For the whole connection, as its streams share a
    /// flow-control window: one may wait long while others go on.
    sent_at: Instant,
    /// When the server said goodbye (GOAWAY). The client closes once it read
    /// everything; one that does not is dropped after [`SEND_WAIT`].
    closing_since: Option<Instant>,
}

enum StreamState {
    /// Reading the request body; Dart has not seen the request yet.
    Body {
        record: Vec<u8>,
        body: Vec<u8>,
        max: usize,
        /// When the body began, for the minimum body rate.
        started: Instant,
        /// When the last body bytes came, for the body timeout.
        since: Instant,
        recv: RecvStream,
        respond: SendResponse<Bytes>,
        head: bool,
    },
    /// Dart has the request; its answer has not come.
    Waiting {
        respond: SendResponse<Bytes>,
        head: bool,
    },
    /// Sending the answer's body.
    Sending {
        send: SendStream<Bytes>,
        queue: VecDeque<Bytes>,
        /// `Some(ok)` once the body is complete; false resets the stream.
        end: Option<bool>,
        /// The Dart stream id of a streamed answer.
        dart_stream: Option<u64>,
    },
}

impl StreamState {
    /// Request body bytes the stream holds.
    fn buffered(&self) -> usize {
        match self {
            Self::Body { body, .. } => body.len(),
            Self::Waiting { .. } | Self::Sending { .. } => 0,
        }
    }

    /// Whether answer bytes wait for the client to take them.
    fn has_queued(&self) -> bool {
        matches!(self, Self::Sending { queue, .. } if !queue.is_empty())
    }

    /// When the stream times out: its request body, or an answer the client,
    /// which last took bytes at `sent_at`, does not read.
    fn due(&self, limits: &Limits, sent_at: Instant) -> Option<Instant> {
        match self {
            Self::Body {
                started,
                since,
                body,
                ..
            } => Some(limits.body_due(*started, *since, body.len())),
            Self::Sending { .. } if self.has_queued() => Some(sent_at + SEND_WAIT),
            Self::Waiting { .. } | Self::Sending { .. } => None,
        }
    }
}

impl H2Connection {
    /// When the connection needs a turn: its idle timeout, the end of its
    /// close, or the first of its streams' timeouts.
    fn due(&self, limits: &Limits) -> Option<Instant> {
        if self.requests.is_empty() {
            return Some(match self.closing_since {
                None => self.idle_since + limits.idle_timeout,
                Some(since) => since.max(self.idle_since) + SEND_WAIT,
            });
        }
        self.requests
            .values()
            .filter_map(|state| state.due(limits, self.sent_at))
            .min()
    }

    /// Answer bytes are about to be queued: when none waited before, the
    /// client's time to take them starts now.
    fn queueing(&mut self, now: Instant) {
        if !self.requests.values().any(StreamState::has_queued) {
            self.sent_at = now;
        }
    }

    /// Starts a graceful close. Returns false when it began before.
    fn shutdown(&mut self, now: Instant) -> bool {
        if self.closing_since.is_some() {
            return false;
        }
        self.closing_since = Some(now);
        if let Phase::Serving(connection) = &mut self.phase {
            connection.graceful_shutdown();
        }
        true
    }

    /// Polls the connection and its streams. Returns whether it is open.
    fn poll(
        &mut self,
        index: usize,
        cx: &mut Context<'_>,
        turn: &mut Turn<'_>,
        sequence: &mut u32,
        streams: &mut HashMap<u64, (usize, u32)>,
    ) -> bool {
        if let Phase::Handshake(handshake) = &mut self.phase {
            match Pin::new(handshake).poll(cx) {
                Poll::Ready(Ok(mut connection)) => {
                    if self.closing_since.is_some() || turn.draining {
                        self.closing_since.get_or_insert(turn.now);
                        connection.graceful_shutdown();
                    }
                    self.phase = Phase::Serving(connection);
                }
                Poll::Ready(Err(_)) => return false,
                Poll::Pending => return true,
            }
        }
        let Phase::Serving(connection) = &mut self.phase else {
            return true;
        };
        // The idle time counts from the last turn with an open request.
        if !self.requests.is_empty() {
            self.idle_since = turn.now;
        }
        // Accepting drives the connection: reads frames, writes queued
        // data. Streams then make progress, and their frames go out on the
        // next accept.
        for _ in 0..2 {
            loop {
                match connection.poll_accept(cx) {
                    Poll::Ready(Some(Ok((request, respond))))
                        if !crate::http::head::is_supported_method(
                            request.method().as_str().as_bytes(),
                        ) =>
                    {
                        // As over HTTP/1.1: no CONNECT, no lowercase methods.
                        let _ = send_head(respond, 501, b"", turn.date_line, Some(0), true);
                    }
                    Poll::Ready(Some(Ok((request, respond)))) if !names_one_host(&request) => {
                        let _ = send_head(respond, 400, b"", turn.date_line, Some(0), true);
                    }
                    Poll::Ready(Some(Ok((request, respond)))) => {
                        let id = *sequence;
                        *sequence = sequence.wrapping_add(1);
                        self.requests.insert(
                            id,
                            begin(request, respond, &self.peer, turn.limits, turn.now),
                        );
                    }
                    Poll::Ready(Some(Err(_)) | None) => return false,
                    Poll::Pending => break,
                }
            }
            let mut buffered: usize = self.requests.values().map(StreamState::buffered).sum();
            let ids: Vec<u32> = self.requests.keys().copied().collect();
            for id in ids {
                let Some(state) = self.requests.remove(&id) else {
                    continue;
                };
                let dart_id = request_id(index, id);
                let mut shared = Shared {
                    buffered: &mut buffered,
                    sent_at: &mut self.sent_at,
                };
                if let Some(state) = progress(state, dart_id, cx, turn, streams, &mut shared) {
                    self.requests.insert(id, state);
                }
            }
        }
        if !self.requests.is_empty() {
            self.idle_since = turn.now;
        }
        true
    }

    /// The connection closed: Dart's waiting requests and streams end.
    fn gone(self, index: usize, outbox: &mut Outbox, streams: &mut HashMap<u64, (usize, u32)>) {
        for (id, state) in self.requests {
            match state {
                StreamState::Waiting { .. } => {
                    outbox.push(request_id(index, id), InboundKind::RequestGone, 0, b"");
                }
                StreamState::Sending {
                    dart_stream: Some(stream),
                    ..
                } => {
                    streams.remove(&stream);
                    outbox.push(stream, InboundKind::StreamGone, 0, b"");
                }
                StreamState::Body { .. } | StreamState::Sending { .. } => {}
            }
        }
    }
}

/// Whether the request names at most one host: a `host` header may only
/// repeat the `:authority` (RFC 9113 section 8.3.1). With two different ones,
/// a proxy could check one while the app uses the other. An authority with
/// user info is refused too, as the RFC forbids it.
fn names_one_host<T>(request: &Request<T>) -> bool {
    let authority = request.uri().authority().map(http::uri::Authority::as_str);
    if authority.is_some_and(|authority| authority.contains('@')) {
        return false;
    }
    let mut hosts = request.headers().get_all(http::header::HOST).iter();
    match (hosts.next(), hosts.next()) {
        (None, _) => true,
        (Some(host), None) => authority
            .is_none_or(|authority| host.as_bytes().eq_ignore_ascii_case(authority.as_bytes())),
        (Some(_), Some(_)) => false,
    }
}

/// A new stream: the request's record, waiting for its body.
fn begin(
    request: Request<RecvStream>,
    respond: SendResponse<Bytes>,
    peer: &Peer,
    limits: &Limits,
    now: Instant,
) -> StreamState {
    let (parts, recv) = request.into_parts();
    let head = parts.method == Method::HEAD;
    let multipart = parts
        .headers
        .get(http::header::CONTENT_TYPE)
        .is_some_and(|value| crate::http::head::is_multipart_form_data(value.as_bytes()));
    let max = if multipart {
        limits.multipart
    } else {
        limits.body
    };
    let target = parts
        .uri
        .path_and_query()
        .map_or("/", http::uri::PathAndQuery::as_str);
    let host = parts.uri.authority().map(http::uri::Authority::as_str);
    let record = request_record(parts.method.as_str(), target, host, &parts.headers, peer);
    StreamState::Body {
        record,
        body: Vec::new(),
        max,
        started: now,
        since: now,
        recv,
        respond,
        head,
    }
}

/// What the streams of a connection share.
struct Shared<'a> {
    /// The request body bytes they hold.
    buffered: &'a mut usize,
    /// See [`H2Connection::sent_at`].
    sent_at: &'a mut Instant,
}

/// Moves a stream on as far as it can now. None when it is over.
fn progress(
    state: StreamState,
    id: u64,
    cx: &mut Context<'_>,
    turn: &mut Turn<'_>,
    streams: &mut HashMap<u64, (usize, u32)>,
    shared: &mut Shared<'_>,
) -> Option<StreamState> {
    match state {
        StreamState::Body {
            record,
            body,
            max,
            started,
            since,
            recv,
            respond,
            head,
        } => read_body(
            BodyRead {
                record,
                body,
                max,
                started,
                since,
                recv,
                respond,
                head,
            },
            id,
            cx,
            turn,
            shared.buffered,
        ),
        StreamState::Waiting { mut respond, head } => match respond.poll_reset(cx) {
            Poll::Ready(_) => {
                turn.outbox.push(id, InboundKind::RequestGone, 0, b"");
                None
            }
            Poll::Pending => Some(StreamState::Waiting { respond, head }),
        },
        StreamState::Sending {
            send,
            queue,
            end,
            dart_stream,
        } => send_some(
            Answer {
                send,
                queue,
                end,
                dart_stream,
            },
            cx,
            turn,
            streams,
            shared.sent_at,
        ),
    }
}

/// The parts of a stream that is reading its request body.
struct BodyRead {
    record: Vec<u8>,
    body: Vec<u8>,
    max: usize,
    started: Instant,
    since: Instant,
    recv: RecvStream,
    respond: SendResponse<Bytes>,
    head: bool,
}

/// Reads a request body as far as it can now. Over the size limit gets
/// 413, over the connection's buffer is refused, and a body that sends
/// nothing for the body timeout, or falls below the minimum body rate, gets
/// 408. A whole body goes to Dart.
fn read_body(
    mut read: BodyRead,
    id: u64,
    cx: &mut Context<'_>,
    turn: &mut Turn<'_>,
    buffered: &mut usize,
) -> Option<StreamState> {
    loop {
        match read.recv.poll_data(cx) {
            Poll::Ready(Some(Ok(chunk))) => {
                let _ = read.recv.flow_control().release_capacity(chunk.len());
                if read.body.len() + chunk.len() > read.max {
                    *buffered -= read.body.len();
                    let _ = send_head(read.respond, 413, b"", turn.date_line, Some(0), true);
                    return None;
                }
                if *buffered + chunk.len() > turn.limits.h2_buffer() {
                    // Dart has not seen it: the client may send it again.
                    *buffered -= read.body.len();
                    read.respond.send_reset(Reason::REFUSED_STREAM);
                    return None;
                }
                *buffered += chunk.len();
                read.body.extend_from_slice(&chunk);
                read.since = turn.now;
            }
            // The client reset the stream before Dart saw it.
            Poll::Ready(Some(Err(_))) => {
                *buffered -= read.body.len();
                return None;
            }
            Poll::Ready(None) => {
                *buffered -= read.body.len();
                turn.outbox.push_record(&read.record, id, read.body);
                // Learn of a reset while Dart works.
                let _ = read.respond.poll_reset(cx);
                return Some(StreamState::Waiting {
                    respond: read.respond,
                    head: read.head,
                });
            }
            Poll::Pending
                if turn.now
                    >= turn
                        .limits
                        .body_due(read.started, read.since, read.body.len()) =>
            {
                *buffered -= read.body.len();
                let _ = send_head(read.respond, 408, b"", turn.date_line, Some(0), true);
                return None;
            }
            Poll::Pending => {
                return Some(StreamState::Body {
                    record: read.record,
                    body: read.body,
                    max: read.max,
                    started: read.started,
                    since: read.since,
                    recv: read.recv,
                    respond: read.respond,
                    head: read.head,
                });
            }
        }
    }
}

/// The parts of a stream that is sending its answer's body.
struct Answer {
    send: SendStream<Bytes>,
    queue: VecDeque<Bytes>,
    end: Option<bool>,
    dart_stream: Option<u64>,
}

/// Sends as much of an answer's body as flow control allows now. None
/// when the stream is over. When the client takes nothing from the connection
/// for [`SEND_WAIT`] the stream is reset, as an HTTP/1.1 connection is
/// closed, so it can't keep answers in memory.
fn send_some(
    answer: Answer,
    cx: &mut Context<'_>,
    turn: &mut Turn<'_>,
    streams: &mut HashMap<u64, (usize, u32)>,
    sent_at: &mut Instant,
) -> Option<StreamState> {
    let Answer {
        mut send,
        mut queue,
        end,
        dart_stream,
    } = answer;
    if send.poll_reset(cx).is_ready() {
        return gone(dart_stream, streams, turn.outbox);
    }
    while let Some(front) = queue.front_mut() {
        send.reserve_capacity(front.len());
        match send.poll_capacity(cx) {
            Poll::Ready(Some(Ok(room))) if room > 0 => {
                let take = room.min(front.len());
                let chunk = front.split_to(take);
                if front.is_empty() {
                    queue.pop_front();
                }
                if send.send_data(chunk, false).is_err() {
                    return gone(dart_stream, streams, turn.outbox);
                }
                *sent_at = turn.now;
                if let Some(stream) = dart_stream {
                    turn.outbox.push(
                        stream,
                        InboundKind::StreamSent,
                        0,
                        &(take as u64).to_le_bytes(),
                    );
                }
            }
            Poll::Ready(Some(Ok(_))) | Poll::Pending if turn.now >= *sent_at + SEND_WAIT => {
                send.send_reset(Reason::CANCEL);
                return gone(dart_stream, streams, turn.outbox);
            }
            Poll::Ready(Some(Ok(_))) | Poll::Pending => break,
            Poll::Ready(Some(Err(_)) | None) => {
                return gone(dart_stream, streams, turn.outbox);
            }
        }
    }
    match end {
        Some(true) if queue.is_empty() => {
            let _ = send.send_data(Bytes::new(), true);
            None
        }
        Some(false) if queue.is_empty() => {
            send.send_reset(Reason::INTERNAL_ERROR);
            None
        }
        _ => Some(StreamState::Sending {
            send,
            queue,
            end,
            dart_stream,
        }),
    }
}

/// The client is gone from a stream that was being sent.
fn gone(
    dart_stream: Option<u64>,
    streams: &mut HashMap<u64, (usize, u32)>,
    outbox: &mut Outbox,
) -> Option<StreamState> {
    if let Some(stream) = dart_stream {
        streams.remove(&stream);
        outbox.push(stream, InboundKind::StreamGone, 0, b"");
    }
    None
}

/// Sends the response head: `status`, Dart's header `lines` (`name:
/// value\r\n`, without HTTP/1 connection headers), the date and the
/// content length when known. `end` ends the stream with the head.
fn send_head(
    mut respond: SendResponse<Bytes>,
    status: u16,
    lines: &[u8],
    date_line: &[u8],
    length: Option<usize>,
    end: bool,
) -> Result<SendStream<Bytes>, h2::Error> {
    let mut response = Response::new(());
    *response.status_mut() =
        StatusCode::from_u16(status).unwrap_or(StatusCode::INTERNAL_SERVER_ERROR);
    let headers = response.headers_mut();
    for line in lines
        .split(|&b| b == b'\n')
        .chain(std::iter::once(date_line))
    {
        add_line(headers, line);
    }
    if let Some(length) = length
        && !matches!(status, 204 | 304)
    {
        headers.insert(http::header::CONTENT_LENGTH, HeaderValue::from(length));
    }
    respond.send_response(response, end)
}

/// Adds one `name: value` line, skipping what HTTP/2 does not allow.
fn add_line(headers: &mut HeaderMap, line: &[u8]) {
    let line = line.strip_suffix(b"\r").unwrap_or(line);
    let line = line.strip_suffix(b"\r\n").unwrap_or(line);
    let Some(colon) = line.iter().position(|&b| b == b':') else {
        return;
    };
    let name = &line[..colon];
    let value = line[colon + 1..].trim_ascii();
    let Ok(name) = HeaderName::from_bytes(&name.to_ascii_lowercase()) else {
        return;
    };
    if matches!(
        name.as_str(),
        "connection"
            | "keep-alive"
            | "proxy-connection"
            | "transfer-encoding"
            | "upgrade"
            | "content-length"
    ) {
        return;
    }
    if let Ok(value) = HeaderValue::from_bytes(value) {
        headers.append(name, value);
    }
}

/// The head and names of a request record (no id or body yet): the method,
/// the target, a `host` from the `:authority`, and the headers. Cookies,
/// which HTTP/2 may split, are joined into one header.
fn request_record(
    method: &str,
    target: &str,
    authority: Option<&str>,
    headers: &HeaderMap,
    peer: &Peer,
) -> Vec<u8> {
    let mut owned: Vec<(&str, Vec<u8>)> = Vec::with_capacity(headers.len() + 1);
    if let Some(host) = authority
        && !headers.contains_key(http::header::HOST)
    {
        owned.push(("host", host.as_bytes().to_vec()));
    }
    let mut cookie: Option<Vec<u8>> = None;
    for (name, value) in headers {
        if name == http::header::COOKIE {
            let joined = cookie.get_or_insert_with(Vec::new);
            if !joined.is_empty() {
                joined.extend_from_slice(b"; ");
            }
            joined.extend_from_slice(value.as_bytes());
        } else {
            owned.push((name.as_str(), value.as_bytes().to_vec()));
        }
    }
    if let Some(cookie) = cookie {
        owned.push(("cookie", cookie));
    }
    let parsed: Vec<httparse::Header<'_>> = owned
        .iter()
        .map(|(name, value)| httparse::Header { name, value })
        .collect();
    let headers_len: usize = owned
        .iter()
        .map(|(name, value)| header_entry_len(name, value))
        .sum();
    let mut out = vec![0; HEAD_LEN + method.len() + target.len() + headers_len];
    RecordHead::request(0, method.len(), target.len(), headers_len, peer).write(&mut out);
    write_names(
        &mut out[HEAD_LEN..],
        method.as_bytes(),
        target.as_bytes(),
        &parsed,
    );
    out
}

/// The connection's bytes for h2: first what the loop read before it knew
/// the protocol, then the socket.
struct H2Io {
    link: Link,
    early: Vec<u8>,
    early_at: usize,
}

impl H2Io {
    fn would_block<T>(result: io::Result<T>) -> Poll<io::Result<T>> {
        match result {
            Err(e) if e.kind() == ErrorKind::WouldBlock => Poll::Pending,
            other => Poll::Ready(other),
        }
    }
}

impl AsyncRead for H2Io {
    fn poll_read(
        mut self: Pin<&mut Self>,
        _cx: &mut Context<'_>,
        buf: &mut ReadBuf<'_>,
    ) -> Poll<io::Result<()>> {
        let this = &mut *self;
        if this.early_at < this.early.len() {
            let take = buf.remaining().min(this.early.len() - this.early_at);
            buf.put_slice(&this.early[this.early_at..this.early_at + take]);
            this.early_at += take;
            if this.early_at == this.early.len() {
                this.early = Vec::new();
                this.early_at = 0;
            }
            return Poll::Ready(Ok(()));
        }
        loop {
            match this.link.read(buf.initialize_unfilled()) {
                Ok(read) => {
                    buf.advance(read);
                    return Poll::Ready(Ok(()));
                }
                Err(e) if e.kind() == ErrorKind::Interrupted => {}
                // The loop polls again on the socket's next event.
                Err(e) if e.kind() == ErrorKind::WouldBlock => return Poll::Pending,
                Err(e) => return Poll::Ready(Err(e)),
            }
        }
    }
}

impl AsyncWrite for H2Io {
    fn poll_write(
        mut self: Pin<&mut Self>,
        _cx: &mut Context<'_>,
        buf: &[u8],
    ) -> Poll<io::Result<usize>> {
        Self::would_block(self.link.write(buf))
    }

    fn poll_flush(mut self: Pin<&mut Self>, _cx: &mut Context<'_>) -> Poll<io::Result<()>> {
        if let Err(e) = self.link.send_backlog() {
            return Poll::Ready(Err(e));
        }
        if self.link.has_backlog() {
            Poll::Pending
        } else {
            Poll::Ready(Ok(()))
        }
    }

    fn poll_shutdown(mut self: Pin<&mut Self>, cx: &mut Context<'_>) -> Poll<io::Result<()>> {
        self.link.notify_close();
        match self.as_mut().poll_flush(cx) {
            Poll::Ready(Ok(())) => {
                let _ = self.link.shutdown(std::net::Shutdown::Write);
                Poll::Ready(Ok(()))
            }
            other => other,
        }
    }
}
