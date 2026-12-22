//! The server loop. It runs on the thread of the Dart isolate.
//!
//! Dart calls `rust_http_run` (a non-leaf FFI call) in a loop. One call:
//! 1. writes the answers Dart gives (response records),
//! 2. runs the timers that are due (408, lingering close, WebSocket waits),
//! 3. accepts, reads and parses new requests into Dart's buffer, plus the
//!    WebSocket and stream messages for Dart.
//!
//! Per connection:
//! - Answers go out in request order. At most [`MAX_INFLIGHT`] requests
//!   wait for answers and at most [`MAX_PENDING`] answer bytes wait to be
//!   written; then Rust stops reading that connection.
//! - Each connection gets one turn per call; a WebSocket reads at most
//!   [`WS_READ`] bytes per turn, so one busy client cannot hold the
//!   isolate.
//! - When Rust closes a connection after an answer, it shuts its own side,
//!   then drops what the client still sends for up to [`LINGER`]
//!   ("lingering close"), so the client does not lose the last answer to
//!   a reset.
//!
//! This file holds the state and the turn. Each submodule adds the methods
//! for one part of the work: `accept`, `read`, `answers`, `streams`,
//! `websocket`, `http2`, `timers`, and `connections` (writing and closing).
//!
//! [`MAX_INFLIGHT`]: crate::limits::MAX_INFLIGHT
//! [`MAX_PENDING`]: crate::limits::MAX_PENDING
//! [`LINGER`]: crate::limits::LINGER
//! [`WS_READ`]: crate::limits::WS_READ

mod accept;
mod answers;
mod connections;
mod http2;
mod read;
mod streams;
mod timers;
mod websocket;

use std::cmp::Reverse;
use std::collections::{BinaryHeap, HashMap, VecDeque};
use std::sync::Arc;
use std::time::{Duration, Instant};

use mio::{Events, Poll, Token, Waker};
use rustls::ServerConfig;
use slab::Slab;

use self::accept::Acceptor;
use crate::compress::Compressor;
use crate::connection::{Connection, NeedsRoom};
use crate::h2::Http2;
use crate::http::render::DateLine;
use crate::limits::{Limits, MAX_ACCEPTS_PER_TURN};
use crate::listener::{Endpoint, ListenerSource};
use crate::protocol::outbox::Outbox;

/// Poll token of the listening socket.
const LISTENER: Token = Token(0);
/// Poll token of the waker.
const WAKER: Token = Token(usize::MAX);
/// First poll token of the HTTP/2 connections.
const H2_TOKEN: usize = 1 << 30;

/// All socket state of one server. Only the owner of its mutex touches it.
pub struct EventLoop {
    poll: Poll,
    events: Events,
    listener: Option<Acceptor>,
    endpoint: Endpoint,
    released: bool,
    connections: Slab<Connection>,
    /// Connections that may have bytes to read or requests to parse.
    ready: VecDeque<usize>,
    /// The listener may have connections to accept.
    accept_pending: bool,
    /// The listener is not registered: accepts are tried on every turn.
    poll_accepts: bool,
    /// Most connections accepted in one turn; see [`MAX_ACCEPTS_PER_TURN`].
    max_accepts_per_turn: usize,
    /// Accept again at this time (after an error or at the limit).
    accept_retry_at: Option<Instant>,
    sequence: u32,
    limits: Limits,
    date: DateLine,
    now: Instant,
    /// One live entry per connection, see [`Connection::timer`].
    timers: BinaryHeap<Reverse<(Instant, usize)>>,
    outbox: Outbox,
    /// Open streamed bodies: stream id to (connection, request sequence).
    streams: HashMap<u64, (usize, u32)>,
    /// WebSocket id to connection.
    websockets: HashMap<u64, usize>,
    /// WebSockets that stopped reading until Dart acknowledges.
    paused_websockets: Vec<usize>,
    draining: bool,
    drained_reported: bool,
    /// The server stops: no lingering close.
    stopped: bool,
    waker: Arc<Waker>,
    /// TLS for accepted connections, when the server has it.
    tls: Option<Arc<ServerConfig>>,
    /// The connections that switched to HTTP/2.
    http2: Http2,
    compressor: Compressor,
    /// The read buffer lent to each connection in turn.
    scratch: Vec<u8>,
    dead: Vec<usize>,
    touched: Vec<usize>,
}

impl EventLoop {
    /// A loop over a bound listener.
    ///
    /// An owned socket is watched by this loop's poller. A socket shared
    /// with other loops ([`ListenerSource::Shared`], Windows) is not: the
    /// loop tries a non-blocking accept on every turn instead, and the idle
    /// helper does the same every [`SHARED_ACCEPT_POLL`].
    ///
    /// # Errors
    /// When the poller or its waker cannot be created.
    pub fn new(
        source: ListenerSource,
        endpoint: impl Into<Endpoint>,
        limits: Limits,
    ) -> std::io::Result<Self> {
        let poll = Poll::new()?;
        let waker = Arc::new(Waker::new(poll.registry(), WAKER)?);
        let listener = Acceptor::new(source, &poll)?;
        let poll_accepts = listener.is_polled();
        Ok(Self {
            poll,
            events: Events::with_capacity(1024),
            listener: Some(listener),
            endpoint: endpoint.into(),
            released: false,
            connections: Slab::with_capacity(1024),
            ready: VecDeque::new(),
            accept_pending: true,
            poll_accepts,
            max_accepts_per_turn: MAX_ACCEPTS_PER_TURN,
            accept_retry_at: None,
            sequence: 0,
            limits,
            date: DateLine::default(),
            now: Instant::now(),
            timers: BinaryHeap::new(),
            outbox: Outbox::default(),
            streams: HashMap::new(),
            websockets: HashMap::new(),
            paused_websockets: Vec::new(),
            draining: false,
            drained_reported: false,
            stopped: false,
            tls: None,
            http2: Http2::default(),
            compressor: Compressor::new(waker.clone()),
            waker,
            scratch: Vec::new(),
            dead: Vec::new(),
            touched: Vec::new(),
        })
    }

    /// The waker of the poller.
    #[must_use]
    pub fn waker(&self) -> Arc<Waker> {
        self.waker.clone()
    }

    /// The bound port.
    #[must_use]
    pub fn port(&self) -> u16 {
        self.endpoint.port()
    }

    /// The poll file descriptor, watched by the idle helper.
    #[cfg(unix)]
    #[must_use]
    pub fn poll_fd(&self) -> i32 {
        use std::os::fd::AsRawFd;
        self.poll.as_raw_fd()
    }

    /// Refreshes the clock and the date line.
    pub fn update_clock(&mut self) {
        self.now = Instant::now();
        self.date.update();
    }

    /// One turn for Dart: writes `answers`, then fills `inbox`. Waits up to
    /// `budget` for requests when none came.
    ///
    /// # Errors
    /// [`NeedsRoom`] when one record is bigger than all of `inbox`.
    pub fn run(
        &mut self,
        answers: &[u8],
        inbox: &mut [u8],
        budget: Duration,
    ) -> Result<usize, NeedsRoom> {
        self.update_clock();
        if self.poll_accepts {
            self.accept_pending = true;
        }
        self.take_compressed();
        if !answers.is_empty() {
            self.respond(answers);
        }
        self.run_timers();
        self.wait(Some(Duration::ZERO));
        let mut got = self.fill(inbox);
        if matches!(got, Ok(0)) && !budget.is_zero() {
            let mut wait = if self.ready.is_empty() {
                budget
            } else {
                Duration::ZERO
            };
            if let Some(at) = self.next_timer() {
                wait = wait.min(at.saturating_duration_since(self.now));
            }
            self.wait(Some(wait));
            self.update_clock();
            self.run_timers();
            got = self.fill(inbox);
        }
        got
    }

    /// Serves TLS with `config` on connections accepted from now on.
    pub fn set_tls(&mut self, config: Arc<ServerConfig>) {
        self.tls = Some(config);
    }

    /// Whether accepts are polled; see [`EventLoop::new`].
    #[must_use]
    pub fn polls_accepts(&self) -> bool {
        self.poll_accepts
    }

    /// Accepts waiting connections now when accepts are polled. Returns
    /// whether Dart has work afterwards.
    pub fn accept_polled(&mut self) -> bool {
        if self.poll_accepts && self.listener.is_some() {
            self.accept_all();
        }
        self.has_work()
    }

    /// Whether Dart has something to do.
    #[must_use]
    pub fn has_work(&self) -> bool {
        !self.ready.is_empty()
            || self.accept_pending
            || !self.outbox.is_empty()
            // A finished gzip job wakes the poller, and on Windows the idle
            // helper consumes that wake-up: the job itself must count.
            || self.compressor.has_done()
            || self.http2.has_work()
    }

    /// Open connections, HTTP/2 ones included (for tests and fuzzing).
    #[must_use]
    pub fn open_connections(&self) -> usize {
        self.connections.len() + self.http2.len()
    }

    /// Starts a graceful shutdown: no new connections, each connection
    /// closes after its current answer. Upgraded sockets belong to the app.
    pub fn start_drain(&mut self) {
        self.draining = true;
        self.close_listener();
        self.http2.start_drain(self.now);
        let all: Vec<usize> = self.connections.iter().map(|(index, _)| index).collect();
        for index in all {
            let connection = &mut self.connections[index];
            connection.closing = true;
            if connection.websocket.is_none()
                && connection.slots.is_empty()
                && connection.body.is_none()
            {
                connection.shut = true;
            }
            self.service(index);
        }
        self.kill_dead();
    }

    /// True once, after a graceful shutdown is over: every connection is
    /// closed or only lingers, and Dart has all messages.
    pub fn take_drained(&mut self) -> bool {
        if self.draining
            && !self.drained_reported
            && self.outbox.is_empty()
            && self.http2.is_drained()
            && self
                .connections
                .iter()
                .all(|(_, c)| c.linger.is_some() || c.is_live_websocket())
        {
            self.drained_reported = true;
            return true;
        }
        false
    }

    /// Stops the loop: closes the listener and every connection now.
    pub fn stop(&mut self) {
        self.stopped = true;
        self.close_listener();
        self.connections.clear();
        self.http2.stop();
        self.compressor.stop();
    }

    /// Waits up to `timeout` for events and handles them. Returns whether
    /// any event came.
    pub fn wait(&mut self, timeout: Option<Duration>) -> bool {
        if self.poll.poll(&mut self.events, timeout).is_err() {
            return false;
        }
        let mut any = false;
        let events = std::mem::replace(&mut self.events, Events::with_capacity(0));
        for event in &events {
            any = true;
            match event.token() {
                LISTENER => self.accept_pending = true,
                WAKER => {}
                Token(token) if token >= H2_TOKEN => self.http2.mark(token - H2_TOKEN),
                Token(token) => {
                    let index = token - 1;
                    let Some(connection) = self.connections.get(index) else {
                        continue;
                    };
                    let readable =
                        event.is_readable() || event.is_read_closed() || event.is_error();
                    let paused = connection.paused
                        || connection.websocket.as_ref().is_some_and(|ws| ws.paused);
                    if event.is_read_closed() || event.is_error() {
                        let connection = &mut self.connections[index];
                        connection.read_closed = true;
                        connection.tell_requests_gone(index, &mut self.outbox);
                    }
                    if readable && !paused {
                        self.queue(index);
                    }
                    if event.is_writable() && self.connections[index].pending() > 0 {
                        self.service(index);
                    }
                }
            }
        }
        self.events = events;
        self.kill_dead();
        any
    }
}

#[cfg(test)]
mod tests;
