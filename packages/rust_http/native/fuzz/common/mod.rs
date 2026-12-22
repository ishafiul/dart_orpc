//! Drives a real event loop over loopback, the way Dart does: a client
//! writes bytes, the loop turns, and an "app" answers every record the loop
//! hands over, steered by a script of fuzz bytes. Shared by the targets.
#![allow(dead_code)]

use std::cell::RefCell;
use std::io::{ErrorKind, Read, Write};
use std::net::{Ipv4Addr, Shutdown, TcpStream};
use std::time::{Duration, Instant};

use rust_http::event_loop::EventLoop;
use rust_http::limits::Limits;
use rust_http::listener::{self, ListenAddress};
use rust_http::protocol::kinds::{OutboundKind, request_flags};
use rust_http::protocol::request_record::{RecordHead, free_external_body};
use rust_http::protocol::response_record::{ResponseRecords, encode};

/// Decisions taken from the fuzz input; zero once it runs out.
pub struct Script<'a> {
    bytes: &'a [u8],
}

impl<'a> Script<'a> {
    pub fn new(bytes: &'a [u8]) -> Self {
        Self { bytes }
    }

    pub fn byte(&mut self) -> u8 {
        let Some((&first, rest)) = self.bytes.split_first() else {
            return 0;
        };
        self.bytes = rest;
        first
    }

    /// Up to `max` bytes.
    pub fn take(&mut self, max: usize) -> &'a [u8] {
        let len = usize::from(self.byte()).min(max).min(self.bytes.len());
        let (taken, rest) = self.bytes.split_at(len);
        self.bytes = rest;
        taken
    }
}

/// Splits `data` at the first `sep` into (client bytes, script bytes).
pub fn split(data: &[u8], sep: &[u8]) -> (Vec<Vec<u8>>, Vec<u8>) {
    let (client, script) = match data.windows(sep.len()).position(|w| w == sep) {
        Some(at) => (&data[..at], &data[at + sep.len()..]),
        None => (data, &[][..]),
    };
    // Client bytes go out in writes cut at each 0xFE byte (dropped), so
    // the loop sees heads, bodies and frames arrive in pieces.
    let writes = client.split(|&b| b == 0xFE).map(<[u8]>::to_vec).collect();
    (writes, script.to_vec())
}

/// Header lines an answer may carry: valid, odd and hostile ones.
const LINES: &[&[u8]] = &[
    b"",
    b"content-type: text/plain\r\n",
    b"content-length: 3\r\n",
    b"content-length: 999\r\n",
    b"transfer-encoding: chunked\r\n",
    b"connection: close\r\n",
    b"set-cookie: a=b\r\nset-cookie: c=d\r\n",
    b"x-bad: a\r\nb\r\n",
    b"content-encoding: gzip\r\n",
    b"upgrade: websocket\r\n",
];

/// One record the loop handed to "Dart".
pub struct Record {
    pub id: u64,
    pub kind: u32,
    pub flags: u32,
    pub body_len: usize,
}

fn records(bytes: &[u8]) -> Vec<Record> {
    let mut out = Vec::new();
    let mut at = 0;
    while at + rust_http::protocol::request_record::HEAD_LEN <= bytes.len() {
        let head = RecordHead::read(&bytes[at..]);
        let end = at + head.record_len();
        if end > bytes.len() {
            break;
        }
        // Dart frees external bodies; so does the fuzzer.
        free_external_body(&bytes[at..end]);
        out.push(Record {
            id: head.id,
            kind: (head.flags >> request_flags::KIND_SHIFT) & 0xff,
            flags: head.flags,
            body_len: end - at - head.body_offset(),
        });
        at = end;
    }
    out
}

/// Writes the app's answer to `record` into `out`.
pub fn answer(record: &Record, script: &mut Script<'_>, next_stream: &mut u64, out: &mut Vec<u8>) {
    match record.kind {
        0 => {
            let lines = LINES[usize::from(script.byte()) % LINES.len()];
            match script.byte() % 7 {
                0 => encode(out, record.id, 200, 0, lines, script.take(64)),
                1 => {
                    *next_stream += 1;
                    let stream = *next_stream;
                    let first = [&stream.to_le_bytes()[..], script.take(32)].concat();
                    encode(out, record.id, 200, 6, lines, &first);
                    for _ in 0..script.byte() % 4 {
                        encode(out, stream, 0, 7, b"", script.take(32));
                    }
                    if script.byte() % 3 != 0 {
                        encode(out, stream, u16::from(script.byte() % 2), 8, b"", b"");
                    }
                }
                2 => {} // never answered
                3 if record.flags & request_flags::WEBSOCKET_UPGRADE != 0 => {
                    let max = u64::from(script.byte()) * 16 + 1;
                    let accept = [record.id.to_le_bytes(), max.to_le_bytes()].concat();
                    encode(out, record.id, 101, 1, b"", &accept);
                    if script.byte() % 2 == 0 {
                        let ms = u64::from(script.byte());
                        encode(out, record.id, 0, 9, b"", &ms.to_le_bytes());
                    }
                }
                4 => encode(out, record.id, 200, 0x100, lines, &b"zip me ".repeat(20)),
                5 => {
                    // Whatever Dart might send, right or wrong.
                    let status = u16::from_le_bytes([script.byte(), script.byte()]);
                    let kind = u16::from_le_bytes([script.byte(), script.byte()]);
                    encode(
                        out,
                        record.id,
                        status,
                        kind,
                        script.take(32),
                        script.take(32),
                    );
                }
                _ => encode(out, record.id, 204, 0x200, b"connection: close\r\n", b""),
            }
        }
        // WebSocket messages: acknowledge, then echo, send, or close.
        1 | 2 => {
            encode(out, record.body_len as u64, 0, 5, b"", b"");
            match script.byte() % 4 {
                0 => encode(out, record.id, 0, 2, b"", b"echo"),
                1 => encode(out, record.id, 0, 3, b"", script.take(64)),
                2 => encode(
                    out,
                    record.id,
                    1000 + u16::from(script.byte() % 16),
                    4,
                    b"",
                    b"bye",
                ),
                _ => {}
            }
        }
        _ => {}
    }
}

/// A loop shared by every input of the process, on loopback.
pub struct Harness {
    core: EventLoop,
    port: u16,
    inbox: Vec<u8>,
}

thread_local! {
    static HARNESSES: RefCell<Vec<(Limits, Harness)>> = const { RefCell::new(Vec::new()) };
}

/// Runs `f` with this thread's harness for `limits`, made the first time.
pub fn with_harness<R>(limits: Limits, f: impl FnOnce(&mut Harness) -> R) -> R {
    HARNESSES.with(|cell| {
        let mut all = cell.borrow_mut();
        let at = match all.iter().position(|(l, _)| *l == limits) {
            Some(at) => at,
            None => {
                all.push((limits, Harness::new(limits)));
                all.len() - 1
            }
        };
        f(&mut all[at].1)
    })
}

/// Small limits, so bodies and messages pass them often.
pub fn small_limits(stream_request_bodies: bool) -> Limits {
    Limits {
        body: 256,
        multipart: 1024,
        body_timeout: Duration::from_secs(30),
        stream_request_bodies,
        idle_timeout: Duration::from_secs(30),
        max_connections: 0,
        ..Limits::default()
    }
}

impl Harness {
    fn new(limits: Limits) -> Self {
        let bound = listener::bind(
            ListenAddress {
                ip: Some(Ipv4Addr::LOCALHOST.into()),
                port: 0,
            },
            false,
        )
        .expect("bind");
        let port = bound.address.port;
        let core = EventLoop::new(bound.listener, bound.address, limits).expect("loop");
        Self {
            core,
            port,
            inbox: vec![0; 1 << 20],
        }
    }

    /// One turn: run the loop with `answers`, then answer what it gave.
    /// Returns how many records it gave.
    fn turn(&mut self, state: &mut Session<'_, '_>, wait: bool) -> usize {
        let budget = if wait {
            Duration::from_millis(1)
        } else {
            Duration::ZERO
        };
        let answers = std::mem::take(&mut state.answers);
        let Ok(n) = self.core.run(&answers, &mut self.inbox, budget) else {
            // Dart would grow its inbox; the fuzzer's is big enough.
            panic!("inbox too small");
        };
        let got = records(&self.inbox[..n]);
        for record in &got {
            match record.kind {
                0 => state.requests.push(record.id),
                1 | 2 => state.websockets.push(record.id),
                _ => {}
            }
            let from = state.answers.len();
            answer(
                record,
                state.script,
                &mut state.next_stream,
                &mut state.answers,
            );
            state.started.extend(stream_starts(&state.answers[from..]));
        }
        got.len()
    }

    /// Turns until a turn gives nothing, waiting only when one gave nothing.
    fn settle(&mut self, state: &mut Session<'_, '_>, client: Option<&mut TcpStream>) {
        let mut sink = [0u8; 64 * 1024];
        let mut client = client;
        for round in 0..8 {
            let got = self.turn(state, round > 0);
            if let Some(client) = client.as_deref_mut() {
                while matches!(client.read(&mut sink), Ok(n) if n > 0) {}
            }
            if got == 0 && state.answers.is_empty() && round > 0 {
                break;
            }
        }
    }

    /// Connects, sends each of `writes` with loop turns in between, reads
    /// what comes back and closes. Then answers what is still open, as Dart
    /// does once a client is gone, and turns until no connection is left.
    pub fn session(&mut self, writes: &[Vec<u8>], script: &mut Script<'_>, extra_answers: &[u8]) {
        // Connections of earlier sessions may still linger (see LINGER).
        let before = self.core.open_connections();
        let Ok(mut client) = TcpStream::connect(("127.0.0.1", self.port)) else {
            return;
        };
        let _ = client.set_nonblocking(true);
        let _ = client.set_nodelay(true);
        let mut state = Session {
            script,
            answers: extra_answers.to_vec(),
            next_stream: 1 << 40,
            requests: Vec::new(),
            websockets: Vec::new(),
            started: stream_starts(extra_answers),
        };
        for write in writes {
            let mut left = &write[..];
            let start = Instant::now();
            while !left.is_empty() && start.elapsed() < Duration::from_millis(100) {
                match client.write(left) {
                    Ok(n) => left = &left[n..],
                    Err(e) if e.kind() == ErrorKind::WouldBlock => {}
                    Err(_) => break,
                }
                if !left.is_empty() {
                    self.settle(&mut state, Some(&mut client));
                }
            }
            self.settle(&mut state, Some(&mut client));
        }
        let _ = client.shutdown(Shutdown::Write);
        self.settle(&mut state, Some(&mut client));
        drop(client);
        // Late answers for everything: some already answered, some not.
        // A request id is also the id of the WebSocket it may have become.
        for id in std::mem::take(&mut state.requests) {
            encode(&mut state.answers, id, 200, 0, b"", b"late");
            encode(&mut state.answers, id, 1000, 4, b"", b"");
        }
        for id in std::mem::take(&mut state.websockets) {
            encode(&mut state.answers, id, 1000, 4, b"", b"");
        }
        // End every stream an answer started, whatever its id: a stream
        // Dart never ends keeps its connection open, by design.
        for stream in std::mem::take(&mut state.started) {
            encode(&mut state.answers, stream, 0, 8, b"", b"");
        }
        let start = Instant::now();
        while self.core.open_connections() > before && start.elapsed() < Duration::from_millis(300)
        {
            self.settle(&mut state, None);
        }
    }
}

/// What one session tracks between turns.
struct Session<'s, 'a> {
    script: &'s mut Script<'a>,
    answers: Vec<u8>,
    next_stream: u64,
    requests: Vec<u64>,
    websockets: Vec<u64>,
    /// The ids of the streams answers started.
    started: Vec<u64>,
}

/// The stream ids that the `StreamStart` records in `answers` start.
fn stream_starts(answers: &[u8]) -> Vec<u64> {
    ResponseRecords::new(answers)
        .filter(|r| r.kind == OutboundKind::StreamStart)
        .filter_map(|r| r.body_word(0))
        .collect()
}
