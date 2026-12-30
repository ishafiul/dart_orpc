//! Tests of the event loop. They drive an [`EventLoop`] the way Dart does:
//! call `run`, read the records, write answers. A small test app answers.
//!
//! Parser-only tests live in `http::head` and `http::body`.
#![allow(
    clippy::cast_possible_truncation,
    clippy::doc_markdown,
    clippy::format_collect,
    clippy::large_stack_arrays,
    clippy::redundant_closure_for_method_calls,
    clippy::similar_names
)]

use super::*;
use crate::compress::{CompressFor, CompressJob};
use crate::http::render::AnswerFraming;
use crate::limits::{
    CLOSE_WAIT, KEEP_WRITE_BUFFER, MAX_INFLIGHT, MAX_PENDING, MAX_TIMEOUT, READ_ROOM, SEND_WAIT,
    WS_OUT_MAX, WS_READ, WS_UNACKED,
};
use crate::listener::{self, ListenAddress};
use crate::protocol::kinds::InboundKind;
use bytes::Bytes;
use std::sync::mpsc;
use tungstenite::protocol::CloseFrame;
use tungstenite::protocol::frame::coding::CloseCode;
use tungstenite::{Message, Utf8Bytes};

const WS_TEXT: u32 = InboundKind::WebSocketText as u32;
const WS_BINARY: u32 = InboundKind::WebSocketBinary as u32;
const WS_CLOSED: u32 = InboundKind::WebSocketClosed as u32;
const STREAM_SENT: u32 = InboundKind::StreamSent as u32;
const STREAM_GONE: u32 = InboundKind::StreamGone as u32;
const REQUEST_GONE: u32 = InboundKind::RequestGone as u32;
use crate::native_memory::ExternalBody;
use crate::protocol::request_record::{HEAD_LEN, RecordHead};
use crate::protocol::response_record::encode as respond_with;
use std::io::Read as _;
use std::io::Write as _;
use std::net::{Ipv4Addr, TcpStream as StdStream};
use std::sync::Mutex;
use tungstenite::WebSocket;

/// The default idle timeout of Dart's `bind`.
const IDLE: Duration = Duration::from_secs(30);

fn limits() -> Limits {
    Limits {
        body: 10,
        multipart: 20,
        stream_request_bodies: false,
        body_timeout: Duration::from_millis(50),
        min_body_rate: 0,
        max_connections: 0,
        idle_timeout: IDLE,
    }
}

impl EventLoop {
    /// `run` with Dart's raw budget in microseconds and a plain size error.
    fn run_us(&mut self, answers: &[u8], inbox: &mut [u8], budget_us: i64) -> Result<usize, usize> {
        let budget = Duration::from_micros(u64::try_from(budget_us).unwrap_or(0));
        self.run(answers, inbox, budget)
            .map_err(|NeedsRoom(size)| size)
    }
}

fn new_core(lim: Limits) -> (EventLoop, u16) {
    let bound = listener::bind(
        ListenAddress {
            ip: Some(Ipv4Addr::LOCALHOST.into()),
            port: 0,
        },
        false,
    )
    .unwrap();
    let port = bound.address.port;
    (
        EventLoop::new(bound.listener, bound.address, lim).unwrap(),
        port,
    )
}

/// A record from Rust.
#[derive(Debug, Clone)]
struct Rec {
    id: u64,
    flags: u32,
    target: String,
    body: Vec<u8>,
    code: u16,
}

impl Rec {
    fn kind(&self) -> u32 {
        (self.flags >> 8) & 0xff
    }
}

fn records(b: &[u8]) -> Vec<Rec> {
    let mut out = Vec::new();
    let mut p = 0;
    while p + HEAD_LEN <= b.len() {
        let head = RecordHead::read(&b[p..]);
        let q = p + HEAD_LEN + usize::from(head.method_len);
        let target = String::from_utf8_lossy(&b[q..q + usize::from(head.target_len)]).into_owned();
        let at = p + head.body_offset();
        let end = p + head.record_len();
        let body = if head.has_external_body() {
            // SAFETY: the record came from the loop and was not freed.
            unsafe { ExternalBody::take(&b[at..end]) }
        } else {
            b[at..end].to_vec()
        };
        out.push(Rec {
            id: head.id,
            flags: head.flags,
            target,
            body,
            code: head.port,
        });
        p = end;
    }
    out
}

/// The test app. `/ws`, `/bye`, `/flood`, and `/wide` accept a
/// WebSocket (ws id = request id, max message 8 bytes or 16 MiB for `/wide`).
/// `/bye` then closes with 4000, and `/flood` sends 2 MB at once. Messages
/// are echoed. `/stream` sends "ab", "cde" as a streamed body. `/exact`,
/// `/liar` and `/short` do the same with `content-length` 5, 3 and 9.
/// `/zip` gzips. Anything else: the target and the body.
fn app(r: &Rec, out: &mut Vec<u8>) {
    match r.kind() {
        0 => match r.target.as_str() {
            t @ ("/ws" | "/bye" | "/flood" | "/wide") if r.flags & 2 != 0 => {
                let max: u64 = if t == "/wide" { 16 << 20 } else { 8 };
                respond_with(
                    out,
                    r.id,
                    101,
                    1,
                    b"",
                    &[r.id.to_le_bytes(), max.to_le_bytes()].concat(),
                );
                match t {
                    "/bye" => respond_with(out, r.id, 4000, 4, b"", b"done"),
                    "/flood" => {
                        for _ in 0..20 {
                            respond_with(out, r.id, 0, 3, b"", &[0u8; 100_000]);
                        }
                    }
                    _ => {}
                }
            }
            t @ ("/stream" | "/exact" | "/liar" | "/short") => {
                let lines: &[u8] = match t {
                    "/exact" => b"content-length: 5\r\n",
                    "/liar" => b"content-length: 3\r\n",
                    "/short" => b"content-length: 9\r\n",
                    _ => b"",
                };
                respond_with(
                    out,
                    r.id,
                    200,
                    6,
                    lines,
                    &[&r.id.to_le_bytes()[..], b"ab"].concat(),
                );
                respond_with(out, r.id, 0, 7, b"", b"cde");
                respond_with(out, r.id, 0, 8, b"", b"");
            }
            // Never answered: the client gives up.
            "/never" => {}
            "/zip" => respond_with(
                out,
                r.id,
                200,
                0x100,
                b"content-encoding: gzip\r\n",
                &b"hello ".repeat(100),
            ),
            t => respond_with(out, r.id, 200, 0, b"", &[t.as_bytes(), &r.body].concat()),
        },
        // echo text and binary
        k @ (1 | 2) => respond_with(out, r.id, 0, k as u16 + 1, b"", &r.body),
        _ => {}
    }
}

/// One turn, like Dart: run, then let the app answer. Returns the records.
fn turn(core: &mut EventLoop, inb: &mut [u8], out: &mut Vec<u8>, budget: i64) -> Vec<Rec> {
    let n = core.run_us(out, inb, budget).expect("room");
    out.clear();
    let recs = records(&inb[..n]);
    for r in &recs {
        app(r, out);
    }
    recs
}

/// Runs the test app on a thread. Returns the port and every record that
/// is not a request.
fn serve(lim: Limits) -> (u16, Arc<Mutex<Vec<Rec>>>) {
    let (mut core, port) = new_core(lim);
    let log = Arc::new(Mutex::new(Vec::new()));
    let seen = log.clone();
    std::thread::spawn(move || {
        let mut inb = vec![0u8; 1 << 18];
        let mut out = Vec::new();
        loop {
            for r in turn(&mut core, &mut inb, &mut out, 1000) {
                if r.kind() != 0 {
                    seen.lock().unwrap().push(r);
                }
            }
        }
    });
    (port, log)
}

fn connect(port: u16) -> StdStream {
    let s = StdStream::connect(("127.0.0.1", port)).unwrap();
    s.set_read_timeout(Some(Duration::from_secs(3))).unwrap();
    s.set_nodelay(true).unwrap();
    s
}

/// Runs the loop until `count` connections are open, or 5 seconds.
/// connect() can return before the server side can accept, and one call
/// that gets WouldBlock does not try again: a test that calls once (or a
/// few times) after connect() fails on a busy machine.
fn accept(core: &mut EventLoop, inb: &mut [u8], count: usize) {
    let end = Instant::now() + Duration::from_secs(5);
    while core.connections.len() < count && Instant::now() < end {
        core.run_us(&[], inb, 1000).unwrap();
    }
    assert_eq!(core.connections.len(), count, "accepted");
}

/// Sends `req`, reads until the server closes (or 3 seconds).
fn send(port: u16, req: &[u8]) -> String {
    let mut s = connect(port);
    s.write_all(req).unwrap();
    let mut out = Vec::new();
    let _ = s.read_to_end(&mut out);
    String::from_utf8_lossy(&out).into_owned()
}

fn wait_for(log: &Mutex<Vec<Rec>>, what: impl Fn(&Rec) -> bool) -> Rec {
    let end = Instant::now() + Duration::from_secs(5);
    while Instant::now() < end {
        if let Some(r) = log.lock().unwrap().iter().find(|r| what(r)) {
            return r.clone();
        }
        std::thread::sleep(Duration::from_millis(5));
    }
    panic!("no such record");
}

#[test]
fn answers_and_bad_requests() {
    let (port, _) = serve(limits());
    let ok = send(
        port,
        b"GET /hi HTTP/1.1\r\nHost: a\r\nConnection: close\r\n\r\n",
    );
    assert!(ok.starts_with("HTTP/1.1 200 OK\r\n"), "{ok:?}");
    assert!(
        ok.contains("content-length: 3\r\n") && ok.ends_with("\r\n\r\n/hi"),
        "{ok:?}"
    );
    assert!(
        send(port, b"HELLO\r\n\r\n").starts_with("HTTP/1.1 400"),
        "400"
    );
    let big = format!(
        "GET / HTTP/1.1\r\nHost: a\r\nX: {}\r\n\r\n",
        "a".repeat(20000)
    );
    assert!(
        send(port, big.as_bytes()).starts_with("HTTP/1.1 431"),
        "431"
    );
    let body =
        b"POST / HTTP/1.1\r\nHost: a\r\nContent-Length: 11\r\nConnection: close\r\n\r\nhello world";
    assert!(send(port, body).starts_with("HTTP/1.1 413"), "413");
    let two =
        b"POST / HTTP/1.1\r\nHost: a\r\nContent-Length: 1\r\nTransfer-Encoding: chunked\r\n\r\n";
    assert!(send(port, two).starts_with("HTTP/1.1 400"), "smuggling");
    let http10 = send(port, b"GET /x HTTP/1.0\r\n\r\n");
    assert!(
        http10.starts_with("HTTP/1.0 200") && http10.contains("connection: close"),
        "{http10:?}"
    );
}

#[test]
fn body_progress_resets_the_idle_timeout() {
    let (mut core, port) = new_core(limits());
    let mut inb = vec![0u8; 1 << 18];
    let mut client = connect(port);
    accept(&mut core, &mut inb, 1);
    let index = core.connections.iter().next().unwrap().0;
    let start = core.now;
    let head = b"POST / HTTP/1.1\r\nHost: a\r\nContent-Length: 20\r\n\r\n";
    let parts = std::iter::once(head.as_slice()).chain(std::iter::repeat_n(b"ab".as_slice(), 10));
    for (step, part) in parts.enumerate() {
        core.now = start + Duration::from_millis(10 * step as u64);
        core.run_timers();
        client.write_all(part).unwrap();

        let deadline = Instant::now() + Duration::from_secs(2);
        loop {
            core.wait(Some(Duration::from_millis(1)));
            assert_eq!(core.fill(&mut inb).unwrap(), 0);
            let connection = &core.connections[index];
            if step == 10 {
                if connection.linger.is_some() {
                    break;
                }
            } else if connection
                .body
                .as_ref()
                .is_some_and(|body| body.last_progress() == core.now)
            {
                break;
            }
            assert!(Instant::now() < deadline, "no progress for part {step}");
        }
    }
    let mut response = String::new();
    client.read_to_string(&mut response).unwrap();
    assert!(response.starts_with("HTTP/1.1 413"), "{response:?}");
}

#[test]
fn body_limits_and_timeout() {
    let (port, _) = serve(limits());
    // too big, and the client waits for "100 Continue": 413 at once
    let head =
        b"POST / HTTP/1.1\r\nHost: a\r\nExpect: 100-continue\r\nContent-Length: 1000000000\r\n\r\n";
    assert!(send(port, head).starts_with("HTTP/1.1 413"), "early 413");
    // too big, whole body sent: read and dropped, then 413 (no reset)
    let full = b"POST / HTTP/1.1\r\nHost: a\r\nContent-Length: 15\r\n\r\n123456789012345";
    assert!(send(port, full).starts_with("HTTP/1.1 413"), "413");
    // a stalled body gets 408 after the idle timeout
    let slow = b"POST / HTTP/1.1\r\nHost: a\r\nContent-Length: 5\r\n\r\nab";
    assert!(send(port, slow).starts_with("HTTP/1.1 408"), "408");
    // a multipart form may be bigger (15 > 10): no 413, it waits for the body
    let form = b"POST / HTTP/1.1\r\nHost: a\r\nContent-Type: multipart/form-data; boundary=x\r\nContent-Length: 15\r\n\r\n";
    assert!(
        send(port, form).starts_with("HTTP/1.1 408"),
        "multipart limit"
    );
    // a chunked body over the limit: 413
    let chunked =
        b"POST / HTTP/1.1\r\nHost: a\r\nTransfer-Encoding: chunked\r\n\r\nc\r\n123456789012\r\n0\r\n\r\n";
    assert!(
        send(port, chunked).starts_with("HTTP/1.1 413"),
        "chunked 413"
    );
}

/// Limits where a body may idle 300 ms and must then average 1000 bytes a
/// second.
fn rate_limits() -> Limits {
    Limits {
        body: 1 << 20,
        multipart: 1 << 20,
        body_timeout: Duration::from_millis(300),
        min_body_rate: 1000,
        ..limits()
    }
}

#[test]
fn a_body_trickled_below_the_minimum_rate_gets_408() {
    let (port, _) = serve(rate_limits());
    let mut client = connect(port);
    client
        .write_all(b"POST /slow HTTP/1.1\r\nHost: a\r\nContent-Length: 100\r\n\r\n")
        .unwrap();
    let started = Instant::now();

    // A byte every 100 ms never idles for 300 ms, but averages 10 bytes a
    // second: it would take 10 s to send the body.
    let mut answer = Vec::new();
    while started.elapsed() < Duration::from_secs(5) {
        if client.write_all(b"x").is_err() {
            break;
        }
        std::thread::sleep(Duration::from_millis(100));
        client.set_nonblocking(true).unwrap();
        let mut buf = [0u8; 256];
        if let Ok(n) = client.read(&mut buf)
            && n > 0
        {
            answer.extend_from_slice(&buf[..n]);
            break;
        }
        client.set_nonblocking(false).unwrap();
    }

    assert!(
        answer.starts_with(b"HTTP/1.1 408"),
        "{:?}",
        String::from_utf8_lossy(&answer)
    );
    assert!(
        started.elapsed() < Duration::from_secs(2),
        "{:?}",
        started.elapsed()
    );
}

#[test]
fn a_body_at_the_minimum_rate_or_faster_is_served() {
    let (port, _) = serve(rate_limits());
    let body = vec![b'y'; 50_000];
    let request = [
        &b"POST /fast HTTP/1.1\r\nHost: a\r\nConnection: close\r\nContent-Length: 50000\r\n\r\n"[..],
        &body,
    ]
    .concat();

    let answer = send(port, &request);

    assert!(answer.starts_with("HTTP/1.1 200"), "{answer:?}");
}

#[test]
fn chunked_body_and_expect_continue() {
    let lim = Limits {
        body: 1 << 20,
        ..limits()
    };
    let (port, _) = serve(lim);
    let req = b"POST /c HTTP/1.1\r\nHost: a\r\nTransfer-Encoding: chunked\r\nConnection: close\r\n\r\n3\r\nabc\r\n2;x=y\r\nde\r\n0\r\nTrailer: 1\r\n\r\n";
    let r = send(port, req);
    assert!(
        r.starts_with("HTTP/1.1 200") && r.ends_with("/cabcde"),
        "{r:?}"
    );
    // a big body in many reads, then a pipelined request after it
    let body = vec![b'x'; 200_000];
    let mut s = connect(port);
    s.write_all(b"POST /big HTTP/1.1\r\nHost: a\r\nContent-Length: 200000\r\n\r\n")
        .unwrap();
    for part in body.chunks(30_000) {
        s.write_all(part).unwrap();
    }
    s.write_all(b"GET /after HTTP/1.1\r\nHost: a\r\nConnection: close\r\n\r\n")
        .unwrap();
    let mut out = Vec::new();
    let _ = s.read_to_end(&mut out);
    let out = String::from_utf8_lossy(&out);
    assert!(
        out.contains(&format!("content-length: {}\r\n", 200_004)),
        "big"
    );
    assert!(out.ends_with("/after"), "pipelined after the body");
    // Expect: 100-continue: the go first, then the answer
    let mut s = connect(port);
    s.write_all(b"POST /e HTTP/1.1\r\nHost: a\r\nExpect: 100-continue\r\nContent-Length: 2\r\nConnection: close\r\n\r\n")
        .unwrap();
    let mut buf = [0u8; 25];
    s.read_exact(&mut buf).unwrap();
    assert_eq!(&buf, b"HTTP/1.1 100 Continue\r\n\r\n");
    s.write_all(b"ok").unwrap();
    let mut rest = String::new();
    let _ = s.read_to_string(&mut rest);
    assert!(
        rest.starts_with("HTTP/1.1 200") && rest.ends_with("/eok"),
        "{rest:?}"
    );
}

/// Runs turns (with no app) until `count` requests came, or 2 seconds.
fn collect(core: &mut EventLoop, inb: &mut [u8], count: usize) -> Vec<Rec> {
    let mut got = Vec::new();
    let end = Instant::now() + Duration::from_secs(2);
    while got.len() < count && Instant::now() < end {
        let n = core.run_us(&[], inb, 1000).unwrap();
        got.extend(records(&inb[..n]));
    }
    got
}

#[test]
fn answers_go_in_order_and_inflight_is_limited() {
    let (mut core, port) = new_core(limits());
    let mut inb = vec![0u8; 1 << 18];
    let mut s = connect(port);
    let all: String = (0..100)
        .map(|i| format!("GET /{i} HTTP/1.1\r\nHost: a\r\n\r\n"))
        .collect();
    s.write_all(all.as_bytes()).unwrap();
    let first = collect(&mut core, &mut inb, 100);
    assert_eq!(first.len(), MAX_INFLIGHT, "stops at the limit");
    // answer in reverse order: the client still gets them in order
    let mut out = Vec::new();
    for r in first.iter().rev() {
        respond_with(&mut out, r.id, 200, 0, b"", r.target.as_bytes());
    }
    let n = core.run_us(&out, &mut inb, 0).unwrap();
    let mut rest = records(&inb[..n]);
    rest.extend(collect(
        &mut core,
        &mut inb,
        100 - MAX_INFLIGHT - rest.len(),
    ));
    assert_eq!(rest.len(), 100 - MAX_INFLIGHT, "reads on after the answers");
    let mut got = vec![0u8; 0];
    let mut buf = [0u8; 65536];
    while !String::from_utf8_lossy(&got).ends_with(&format!("/{}", MAX_INFLIGHT - 1)) {
        let k = s.read(&mut buf).unwrap();
        got.extend_from_slice(&buf[..k]);
    }
    let text = String::from_utf8_lossy(&got);
    let bodies: Vec<&str> = text
        .split("\r\n\r\n")
        .skip(1)
        .map(|b| &b[..b.find("HTTP").unwrap_or(b.len())])
        .collect();
    let want: Vec<String> = (0..MAX_INFLIGHT).map(|i| format!("/{i}")).collect();
    assert_eq!(bodies, want);
}

/// Sequence numbers count on the whole loop, so one connection's waiting
/// requests need not be numbered one after another: the second of them
/// still gets its answer.
#[test]
fn answers_reach_a_connection_whose_requests_are_not_numbered_in_a_row() {
    let (mut core, port) = new_core(limits());
    let mut inb = vec![0u8; 1 << 18];
    let mut a = connect(port);
    let mut b = connect(port);
    accept(&mut core, &mut inb, 2);
    a.write_all(b"GET /a1 HTTP/1.1\r\nHost: a\r\n\r\n").unwrap();
    let mut got = collect(&mut core, &mut inb, 1);
    // another connection takes the next number
    b.write_all(b"GET /b1 HTTP/1.1\r\nHost: a\r\n\r\n").unwrap();
    got.extend(collect(&mut core, &mut inb, 1));
    // a's second request waits behind its first
    a.write_all(b"GET /a2 HTTP/1.1\r\nHost: a\r\n\r\n").unwrap();
    got.extend(collect(&mut core, &mut inb, 1));
    let targets: Vec<&str> = got.iter().map(|r| r.target.as_str()).collect();
    assert_eq!(targets, ["/a1", "/b1", "/a2"]);
    let mut out = Vec::new();
    for r in &got {
        respond_with(&mut out, r.id, 200, 0, b"", r.target.as_bytes());
    }
    core.run_us(&out, &mut inb, 0).unwrap();
    let mut text = String::new();
    let mut buf = [0u8; 4096];
    let end = Instant::now() + Duration::from_secs(2);
    while !text.ends_with("/a2") && Instant::now() < end {
        core.run_us(&[], &mut inb, 1000).unwrap();
        a.set_read_timeout(Some(Duration::from_millis(20))).unwrap();
        if let Ok(k) = a.read(&mut buf) {
            text.push_str(&String::from_utf8_lossy(&buf[..k]));
        }
    }
    assert!(text.contains("/a1HTTP/1.1"), "{text:?}");
    assert!(text.ends_with("/a2"), "the second answer is lost: {text:?}");
    let mut text_b = vec![0u8; 4096];
    let k = b.read(&mut text_b).unwrap();
    assert!(String::from_utf8_lossy(&text_b[..k]).ends_with("/b1"));
}

fn ws_client(port: u16, path: &str) -> WebSocket<StdStream> {
    let (ws, res) =
        tungstenite::client(format!("ws://127.0.0.1:{port}{path}"), connect(port)).unwrap();
    assert_eq!(res.status(), 101);
    ws
}

#[test]
fn websocket_messages_both_ways() {
    let (port, log) = serve(limits());
    let mut ws = ws_client(port, "/ws");
    ws.send(Message::text("hi")).unwrap();
    assert_eq!(ws.read().unwrap(), Message::text("hi"));
    ws.send(Message::binary(vec![1, 2])).unwrap();
    assert_eq!(ws.read().unwrap(), Message::binary(vec![1, 2]));
    ws.send(Message::Ping(Bytes::from_static(b"p"))).unwrap();
    assert_eq!(ws.read().unwrap(), Message::Pong(Bytes::from_static(b"p")));
    ws.close(Some(CloseFrame {
        code: CloseCode::Normal,
        reason: Utf8Bytes::from_static("bye"),
    }))
    .unwrap();
    while ws.read().is_ok() {}
    let closed = wait_for(&log, |r| r.kind() == WS_CLOSED);
    assert_eq!((closed.code, closed.body.as_slice()), (1000, &b"bye"[..]));
    let texts: Vec<_> = log
        .lock()
        .unwrap()
        .iter()
        .filter(|r| r.id == closed.id)
        .map(|r| r.kind())
        .collect();
    assert_eq!(
        texts,
        vec![WS_TEXT, WS_BINARY, WS_CLOSED],
        "one closed record"
    );
}

#[test]
fn websocket_too_big_closes_with_1009() {
    let (port, log) = serve(limits());
    let mut ws = ws_client(port, "/ws");
    ws.send(Message::text("123456789")).unwrap();
    let Ok(Message::Close(Some(frame))) = ws.read() else {
        panic!("no close frame")
    };
    assert_eq!(frame.code, CloseCode::Size);
    assert_eq!(wait_for(&log, |r| r.kind() == WS_CLOSED).code, 1009);
}

#[test]
fn websocket_close_from_dart() {
    let (port, log) = serve(limits());
    let mut ws = ws_client(port, "/bye");
    let Ok(Message::Close(Some(frame))) = ws.read() else {
        panic!("no close frame")
    };
    assert_eq!(
        (u16::from(frame.code), frame.reason.as_str()),
        (4000, "done")
    );
    while ws.read().is_ok() {} // answers the close
    // the client answered the close: Rust reports its code
    assert_eq!(wait_for(&log, |r| r.kind() == WS_CLOSED).code, 4000);
}

/// Dart queues more than the cap (1 MiB here) at once: the socket closes
/// with 1008, without sending the queued messages.
#[test]
fn websocket_queue_over_the_cap_closes_with_1008() {
    let (port, log) = serve(limits());
    let mut ws = ws_client(port, "/flood");
    let Ok(Message::Close(Some(frame))) = ws.read() else {
        panic!("no close frame")
    };
    assert_eq!(frame.code, CloseCode::Policy);
    assert_eq!(wait_for(&log, |r| r.kind() == WS_CLOSED).code, 1008);
}

/// Upgrades a client (on its own thread) on a core that the test drives.
/// Returns the ws id and the client thread's channel to send messages.
fn ws_on(
    core: &mut EventLoop,
    inb: &mut [u8],
    port: u16,
    path: &'static str,
) -> (u64, mpsc::Sender<Message>) {
    let (tx, rx) = mpsc::channel::<Message>();
    std::thread::spawn(move || {
        let mut ws = ws_client(port, path);
        for m in rx {
            let _ = ws.send(m);
        }
        std::thread::sleep(Duration::from_secs(10)); // never reads
    });
    (upgrade(core, inb), tx)
}

/// Answers the next upgrade request and runs until the WebSocket is live.
/// Returns the ws id (= the request id).
fn upgrade(core: &mut EventLoop, inb: &mut [u8]) -> u64 {
    let req = collect(core, inb, 1).pop().expect("upgrade request");
    let mut out = Vec::new();
    app(&req, &mut out);
    core.run_us(&out, inb, 0).unwrap();
    for _ in 0..50 {
        core.run_us(&[], inb, 1000).unwrap();
    }
    req.id
}

/// A client that sends `bytes` of ping frames (`size` bytes of data each,
/// 6 bytes of frame head) after the
/// upgrade. With `read` it reads and drops the pongs, else it never reads.
/// Returns the index of its connection.
fn ping_flood(
    core: &mut EventLoop,
    inb: &mut [u8],
    port: u16,
    read: bool,
    size: u8,
    bytes: usize,
) -> usize {
    std::thread::spawn(move || {
        let ws = ws_client(port, "/wide");
        let mut s = ws.get_ref().try_clone().unwrap();
        // big buffers: many frames wait at once, more than one turn reads
        let _ = socket2::SockRef::from(&s).set_send_buffer_size(4 << 20);
        if read {
            let mut r = s.try_clone().unwrap();
            std::thread::spawn(move || {
                let mut buf = [0u8; 65536];
                while r.read(&mut buf).is_ok_and(|k| k > 0) {}
            });
        }
        let mut frame = vec![0x89, 0x80 | size, 0, 0, 0, 0];
        frame.extend_from_slice(&vec![b'p'; size.into()]);
        let _ = s.write_all(&frame.repeat(bytes / frame.len()));
        std::thread::sleep(Duration::from_secs(10));
    });
    let idx = (upgrade(core, inb) >> 32) as usize;
    let _ =
        socket2::SockRef::from(&core.connections[idx].link.socket).set_recv_buffer_size(4 << 20);
    idx
}

/// A client floods pings: one call reads only a share of them, and the
/// request of another client gets its turn in the same call.
#[test]
fn websocket_ping_flood_does_not_hold_the_loop() {
    let (mut core, port) = new_core(limits());
    let mut inb = vec![0u8; 1 << 18];
    let idx = ping_flood(&mut core, &mut inb, port, true, 20, 64 << 20);
    let mut s = connect(port);
    // On a busy machine the accept, the request and the flood bytes can
    // all come late. So do not trust a sleep: call until a call gets the
    // request while the flood is "full": more than two shares of it wait
    // and no pong waits (a pong backlog pauses the flood, see `ws_read`).
    let mut peek = vec![0u8; 2 * WS_READ + 1];
    let mut asked = false;
    // only a limit to give up: the result does not depend on time
    let end = Instant::now() + Duration::from_secs(10);
    let pongs = loop {
        assert!(
            Instant::now() < end,
            "no call got the other request while the flood waited"
        );
        let c = &core.connections[idx];
        let full = c.pending() == 0
            && !c.websocket.as_ref().unwrap().paused
            && c.link.socket.peek(&mut peek).is_ok_and(|k| k > 2 * WS_READ);
        let before = c.written;
        if full && !asked {
            s.write_all(b"GET /other HTTP/1.1\r\nHost: a\r\n\r\n")
                .unwrap();
            asked = true;
        }
        if !full {
            std::thread::sleep(Duration::from_millis(1)); // the client fills
        }
        let n = core.run_us(&[], &mut inb, 0).unwrap();
        if records(&inb[..n]).iter().any(|r| r.target == "/other") {
            if full {
                let c = &core.connections[idx];
                break c.written + c.pending() as u64 - before;
            }
            asked = false; // came in a call that proves nothing: ask again
        }
    };
    assert!(
        core.ready.contains(&idx),
        "the flood waits for its next turn"
    );
    // A count, not a time. Each ping is 26 bytes and gets one pong of 22
    // bytes, so the pongs count the bytes read in that call. One share is
    // WS_READ bytes; tungstenite may also hold less than one READ_ROOM of
    // frames from the last call, and owe one pong. The pongs of that
    // (under 235 KiB) stay under the pong cap WS_OUT_MAX, so the cap does
    // not stop the call. Without the share, the cap stops it only after
    // more than WS_OUT_MAX / 22 pings (over 300 KiB read).
    let pings = pongs / 22;
    assert!(
        pings * 26 <= (WS_READ + READ_ROOM + 26) as u64,
        "one call read {pings} pings, more than one share"
    );
}

/// A client sends pings and never reads the pongs: Rust stops reading its
/// frames, so the pongs do not fill the memory.
#[test]
fn websocket_pongs_for_a_client_that_does_not_read_are_capped() {
    let (mut core, port) = new_core(limits());
    let mut inb = vec![0u8; 1 << 18];
    let idx = ping_flood(&mut core, &mut inb, port, false, 125, 8 << 20);
    let end = Instant::now() + Duration::from_millis(500);
    while Instant::now() < end {
        core.run_us(&[], &mut inb, 1000).unwrap();
    }
    let c = &core.connections[idx];
    assert!(c.pending() <= WS_OUT_MAX + WS_READ, "{} waits", c.pending());
    assert!(c.websocket.as_ref().unwrap().paused, "reading stopped");
}

/// While Dart has too many bytes not acknowledged, Rust reads no frame.
/// The ack starts reading again. Nothing is lost.
#[test]
fn websocket_pauses_until_dart_acknowledges() {
    let (mut core, port) = new_core(limits());
    let mut inb = vec![0u8; 1 << 18];
    let (id, tx) = ws_on(&mut core, &mut inb, port, "/ws");
    core.outbox.force_unacked(WS_UNACKED + 1);
    tx.send(Message::text("hi")).unwrap();
    let paused = collect(&mut core, &mut inb, 1);
    assert!(paused.is_empty(), "read while paused");
    let mut ack = Vec::new();
    respond_with(&mut ack, (WS_UNACKED + 1) as u64, 0, 5, b"", b"");
    let n = core.run_us(&ack, &mut inb, 0).unwrap();
    let mut got = records(&inb[..n]);
    got.extend(collect(&mut core, &mut inb, 1 - got.len()));
    assert_eq!(
        (got[0].id, got[0].kind(), got[0].body.as_slice()),
        (id, WS_TEXT, &b"hi"[..])
    );
    assert_eq!(core.outbox.unacked_websocket_bytes(), 2);
}

/// Runs the timers as if `later` passed. Returns the records for Dart.
fn after(core: &mut EventLoop, inb: &mut [u8], later: Duration) -> Vec<Rec> {
    core.now = Instant::now() + later;
    core.run_timers();
    let n = core.fill(inb).unwrap();
    records(&inb[..n])
}

/// The client never answers the close of Dart: after CLOSE_WAIT the
/// socket is dropped, with 1006.
#[test]
fn websocket_close_ends_when_the_client_does_not_answer() {
    let (mut core, port) = new_core(limits());
    let mut inb = vec![0u8; 1 << 18];
    let (id, _tx) = ws_on(&mut core, &mut inb, port, "/ws");
    let mut out = Vec::new();
    respond_with(&mut out, id, 0, 4, b"", b"");
    core.run_us(&out, &mut inb, 0).unwrap();
    assert!(
        after(&mut core, &mut inb, CLOSE_WAIT / 2).is_empty(),
        "too early"
    );
    let got = after(&mut core, &mut inb, CLOSE_WAIT + Duration::from_millis(10));
    assert_eq!(
        (got[0].id, got[0].kind(), got[0].code),
        (id, WS_CLOSED, 1006)
    );
}

/// A client that does not read: a send that makes no progress drops the
/// socket after SEND_WAIT, with 1006.
#[test]
fn websocket_send_ends_when_the_client_does_not_read() {
    let (mut core, port) = new_core(limits());
    let mut inb = vec![0u8; 1 << 18];
    let (id, _tx) = ws_on(&mut core, &mut inb, port, "/ws");
    core.connections[(id >> 32) as usize].block_writes = true;
    let mut out = Vec::new();
    respond_with(&mut out, id, 0, 3, b"", b"pending");
    core.run_us(&out, &mut inb, 0).unwrap();
    assert!(
        core.connections.iter().any(|(_, c)| c.pending() > 0),
        "a send waits"
    );
    assert!(
        after(&mut core, &mut inb, SEND_WAIT / 2).is_empty(),
        "too early"
    );
    let got = after(&mut core, &mut inb, SEND_WAIT + IDLE);
    assert_eq!(
        (got[0].id, got[0].kind(), got[0].code),
        (id, WS_CLOSED, 1006)
    );
}

/// The parts of a streamed body reach the client in order. Dart hears
/// how many bytes went out, part by part.
#[test]
fn streamed_body_sends_parts_and_counts_them() {
    let (port, log) = serve(limits());
    let r = send(
        port,
        b"GET /stream HTTP/1.1\r\nHost: a\r\nConnection: close\r\n\r\n",
    );
    assert!(r.contains("transfer-encoding: chunked\r\n"), "{r:?}");
    assert!(
        r.ends_with("\r\n\r\n2\r\nab\r\n3\r\ncde\r\n0\r\n\r\n"),
        "{r:?}"
    );
    // the byte counts reach 5 (2 + 3)
    let end = Instant::now() + Duration::from_secs(5);
    loop {
        let sum: u64 = log
            .lock()
            .unwrap()
            .iter()
            .filter(|r| r.kind() == STREAM_SENT)
            .map(|r| u64::from_le_bytes(r.body[..8].try_into().unwrap()))
            .sum();
        if sum == 5 {
            break;
        }
        assert!(Instant::now() < end && sum < 5, "sent {sum}");
        std::thread::sleep(Duration::from_millis(5));
    }
    // HEAD: no body, Dart is told to stop
    let head = send(
        port,
        b"HEAD /stream HTTP/1.1\r\nHost: a\r\nConnection: close\r\n\r\n",
    );
    assert!(
        head.ends_with("\r\n\r\n") && !head.contains("ab"),
        "{head:?}"
    );
    wait_for(&log, |r| r.kind() == STREAM_GONE);
}

/// A finished gzip job is work for Dart, also when its wake-up was taken
/// by someone else (the Windows idle helper polls the loop itself).
#[test]
fn a_finished_gzip_job_counts_as_work() {
    let (mut core, _) = new_core(limits());
    let mut inb = vec![0u8; 1 << 16];
    core.run_us(&[], &mut inb, 0).unwrap();
    assert!(!core.has_work());
    core.compressor.submit(CompressJob {
        connection: 0,
        sequence: 0,
        status: 200,
        lines: Vec::new(),
        body: b"zip".repeat(100),
        date_line: Vec::new(),
        answer: CompressFor::Http1(AnswerFraming::default()),
    });
    let end = Instant::now() + Duration::from_secs(5);
    while !core.compressor.has_done() && Instant::now() < end {
        std::thread::sleep(Duration::from_millis(2));
    }
    core.wait(Some(Duration::ZERO)); // takes the wake-up, like the helper
    assert!(core.has_work());
}

/// Windows: two loops share one socket, accept from it directly, and both
/// serve the requests they take.
#[cfg(windows)]
#[test]
fn loops_sharing_one_socket_both_serve() {
    let first = listener::bind(
        ListenAddress {
            ip: Some(Ipv4Addr::LOCALHOST.into()),
            port: 0,
        },
        true,
    )
    .unwrap();
    let port = first.address.port;
    let second = listener::bind(first.address, true).unwrap();
    let mut loops = [
        EventLoop::new(first.listener, first.address, limits()).unwrap(),
        EventLoop::new(second.listener, second.address, limits()).unwrap(),
    ];
    let clients: Vec<StdStream> = (0..8)
        .map(|_| {
            let mut client = connect(port);
            client
                .write_all(b"GET /shared HTTP/1.1\r\nHost: a\r\nConnection: close\r\n\r\n")
                .unwrap();
            client
        })
        .collect();
    let mut inb = vec![0u8; 1 << 16];
    let mut served = [0usize; 2];
    let end = Instant::now() + Duration::from_secs(5);
    while served.iter().sum::<usize>() < clients.len() && Instant::now() < end {
        for (index, core) in loops.iter_mut().enumerate() {
            core.accept_polled();
            let n = core.run_us(&[], &mut inb, 1000).unwrap();
            served[index] += records(&inb[..n]).len();
        }
    }
    assert_eq!(
        served.iter().sum::<usize>(),
        clients.len(),
        "served: {served:?}"
    );
    for core in &mut loops {
        core.stop();
    }
}

/// A burst of new connections is accepted over several turns, so one turn
/// never spends itself accepting while open connections wait.
#[test]
fn accepts_are_capped_per_turn() {
    let (mut core, port) = new_core(limits());
    // Below macOS's default listen queue of 128, so every connect is queued.
    core.max_accepts_per_turn = 50;
    let mut inb = vec![0u8; 1 << 16];
    let burst = core.max_accepts_per_turn + 30;
    let clients: Vec<StdStream> = (0..burst).map(|_| connect(port)).collect();
    std::thread::sleep(Duration::from_millis(200));

    core.run_us(&[], &mut inb, 0).unwrap();
    assert_eq!(
        core.connections.len(),
        core.max_accepts_per_turn,
        "one turn's accepts"
    );
    assert!(core.has_work(), "the rest are accepted on the next turn");

    let end = Instant::now() + Duration::from_secs(5);
    while core.connections.len() < burst && Instant::now() < end {
        core.run_us(&[], &mut inb, 0).unwrap();
    }
    assert_eq!(core.connections.len(), burst);
    drop(clients);
}

#[test]
fn gzip_runs_on_the_helper_thread() {
    let (port, _) = serve(limits());
    let r = {
        let mut s = connect(port);
        s.write_all(b"GET /zip HTTP/1.1\r\nHost: a\r\nConnection: close\r\n\r\n")
            .unwrap();
        let mut out = Vec::new();
        let _ = s.read_to_end(&mut out);
        out
    };
    let at = r.windows(4).position(|w| w == b"\r\n\r\n").unwrap() + 4;
    let mut back = Vec::new();
    flate2::read::GzDecoder::new(&r[at..])
        .read_to_end(&mut back)
        .unwrap();
    assert_eq!(back, b"hello ".repeat(100));
}

/// A graceful shutdown: no new connections, the open request gets its
/// answer (with `connection: close`), then it is done.
#[test]
fn graceful_shutdown_finishes_open_requests() {
    let (mut core, port) = new_core(limits());
    let mut inb = vec![0u8; 1 << 18];
    let mut s = connect(port);
    s.write_all(b"GET /open HTTP/1.1\r\nHost: a\r\n\r\n")
        .unwrap();
    let req = collect(&mut core, &mut inb, 1).pop().unwrap();
    core.start_drain();
    assert!(
        StdStream::connect(("127.0.0.1", port)).is_err(),
        "no new connections"
    );
    assert!(!core.take_drained(), "a request is open");
    let mut out = Vec::new();
    respond_with(&mut out, req.id, 200, 0, b"", b"bye");
    core.run_us(&out, &mut inb, 0).unwrap();
    let mut got = String::new();
    let _ = s.read_to_string(&mut got);
    assert!(
        got.contains("connection: close\r\n") && got.ends_with("bye"),
        "{got:?}"
    );
    for _ in 0..100 {
        core.run_us(&[], &mut inb, 1000).unwrap();
        if core.take_drained() {
            return;
        }
    }
    panic!("not done");
}

/// A client pipelines requests and never reads the answers: Rust stops
/// reading its requests while the answers wait, so memory stays small.
#[test]
fn pipelined_requests_stop_while_answers_wait() {
    let (mut core, port) = new_core(limits());
    let mut inb = vec![0u8; 1 << 18];
    let mut s = connect(port);
    let all: String = (0..300)
        .map(|i| format!("GET /{i} HTTP/1.1\r\nHost: a\r\n\r\n"))
        .collect();
    s.write_all(all.as_bytes()).unwrap();
    let body = vec![b'x'; 200_000];
    let (mut seen, mut out) = (0, Vec::new());
    let end = Instant::now() + Duration::from_millis(500);
    while Instant::now() < end {
        let n = core.run_us(&out, &mut inb, 1000).unwrap();
        out.clear();
        for r in records(&inb[..n]) {
            seen += 1;
            respond_with(&mut out, r.id, 200, 0, b"", &body);
        }
    }
    let pending: usize = core.connections.iter().map(|(_, c)| c.pending()).sum();
    assert!(seen < 300, "read all {seen} requests");
    assert!(
        pending < MAX_PENDING + MAX_INFLIGHT * body.len(),
        "{pending} bytes wait"
    );
}

/// A client that never reads its answer: when the write makes no progress
/// for SEND_WAIT, the connection is closed.
#[test]
fn answer_to_a_client_that_does_not_read_times_out() {
    let (mut core, port) = new_core(limits());
    let mut inb = vec![0u8; 1 << 18];
    let mut s = connect(port);
    s.write_all(b"GET /big HTTP/1.1\r\nHost: a\r\n\r\n")
        .unwrap();
    let req = collect(&mut core, &mut inb, 1).pop().unwrap();
    core.connections[(req.id >> 32) as usize].block_writes = true;
    let mut out = Vec::new();
    respond_with(&mut out, req.id, 200, 0, b"", b"pending");
    core.run_us(&out, &mut inb, 0).unwrap();
    assert!(
        core.connections.iter().any(|(_, c)| c.pending() > 0),
        "waits"
    );
    after(&mut core, &mut inb, SEND_WAIT / 2);
    assert_eq!(core.connections.len(), 1, "too early");
    after(&mut core, &mut inb, SEND_WAIT + Duration::from_secs(1));
    assert_eq!(core.connections.len(), 0, "closed");
}

/// The idle time of a keep-alive connection counts from its last answer,
/// not from its last request.
#[test]
fn idle_time_counts_from_the_answer() {
    let (mut core, port) = new_core(limits());
    let mut inb = vec![0u8; 1 << 18];
    let mut s = connect(port);
    s.write_all(b"GET /slow HTTP/1.1\r\nHost: a\r\n\r\n")
        .unwrap();
    let req = collect(&mut core, &mut inb, 1).pop().unwrap();
    // Dart answers 20 seconds later
    core.now = Instant::now() + Duration::from_secs(20);
    let mut out = Vec::new();
    respond_with(&mut out, req.id, 200, 0, b"", b"done");
    core.respond(&out);
    after(&mut core, &mut inb, IDLE + Duration::from_secs(5));
    assert_eq!(
        core.connections.len(),
        1,
        "closed 5 seconds after the answer"
    );
    after(&mut core, &mut inb, IDLE + Duration::from_secs(25));
    assert_eq!(core.connections.len(), 0, "idle for IDLE");
}

/// A longer idle timeout (eg. for a load balancer that keeps connections
/// for 60 seconds) keeps an idle connection past the default 30 seconds.
#[test]
fn idle_timeout_comes_from_the_limits() {
    let (mut core, port) = new_core(Limits {
        idle_timeout: Duration::from_secs(65),
        ..limits()
    });
    let mut inb = vec![0u8; 1 << 18];
    let _s = connect(port);
    accept(&mut core, &mut inb, 1);
    after(&mut core, &mut inb, Duration::from_secs(60));
    assert_eq!(core.connections.len(), 1, "open after 60 seconds");
    after(&mut core, &mut inb, Duration::from_secs(66));
    assert_eq!(core.connections.len(), 0, "closed after 65 seconds");
}

/// A streamed body with `content-length`: the right count keeps the
/// connection. Too many bytes stop at the length, too few cut the body.
/// Both close the connection, so the next request gets no answer that a
/// client could mix up with the rest of the body.
#[test]
fn streamed_body_keeps_to_its_content_length() {
    let (port, log) = serve(limits());
    let two = |path: &str| {
        let req = format!(
            "GET {path} HTTP/1.1\r\nHost: a\r\n\r\nGET /next HTTP/1.1\r\nHost: a\r\nConnection: close\r\n\r\n"
        );
        send(port, req.as_bytes())
    };
    let exact = two("/exact");
    assert!(
        exact.contains("content-length: 5\r\n") && exact.contains("\r\n\r\nabcdeHTTP/1.1 200"),
        "{exact:?}"
    );
    assert!(exact.ends_with("/next"), "{exact:?}");
    let liar = two("/liar");
    assert!(liar.ends_with("\r\n\r\nabc"), "{liar:?}");
    wait_for(&log, |r| r.kind() == STREAM_GONE);
    let short = two("/short");
    assert!(short.ends_with("\r\n\r\nabcde"), "{short:?}");
}

/// `Content-Length` is ASCII digits only. `+5`, a list or other white
/// space gets 400, so no proxy in front can read another length.
#[test]
fn content_length_is_digits_only() {
    let (port, _) = serve(limits());
    for cl in [
        "+5",
        "5, 5",
        "5\u{a0}",
        "0x5",
        "-5",
        "",
        "99999999999999999999999",
    ] {
        let req = format!("POST / HTTP/1.1\r\nHost: a\r\nContent-Length: {cl}\r\n\r\nhello");
        let r = send(port, req.as_bytes());
        assert!(r.starts_with("HTTP/1.1 400"), "{cl:?}: {r:?}");
    }
    let r = send(
        port,
        b"POST /p HTTP/1.1\r\nHost: a\r\nContent-Length: 5\r\nContent-Length: 5\r\nConnection: close\r\n\r\nhello",
    );
    assert!(r.ends_with("/phello"), "the same length twice: {r:?}");
}

/// A huge body timeout from Dart does not overflow the clock.
#[test]
fn huge_body_timeout_is_cut() {
    let lim = Limits::from_dart(1, 1, i64::MAX, 0, 0, i64::MAX);
    assert_eq!(lim.body_timeout, MAX_TIMEOUT);
    assert_eq!(lim.idle_timeout, MAX_TIMEOUT);
    let _ = Instant::now() + lim.body_timeout + lim.idle_timeout; // no panic
}

/// With a connection limit, Rust stops accepting at the limit, and accepts
/// again when a connection closes. An idle connection holds no read buffer.
#[test]
fn connection_limit_and_no_buffer_for_idle_connections() {
    let (mut core, port) = new_core(Limits {
        max_connections: 1,
        ..limits()
    });
    let mut inb = vec![0u8; 1 << 18];
    let a = connect(port);
    accept(&mut core, &mut inb, 1);
    let (_, c) = core.connections.iter().next().unwrap();
    assert_eq!(
        c.read_buf.capacity(),
        0,
        "an idle connection holds a buffer"
    );
    let mut b = connect(port); // waits in the listen queue
    b.write_all(b"GET /b HTTP/1.1\r\nHost: a\r\nConnection: close\r\n\r\n")
        .unwrap();
    assert!(collect(&mut core, &mut inb, 1).is_empty(), "over the limit");
    assert_eq!(core.connections.len(), 1);
    drop(a);
    let got = collect(&mut core, &mut inb, 1);
    assert_eq!(got.first().map(|r| r.target.as_str()), Some("/b"));
}

/// Reads go into the core's one shared buffer. A keep-alive connection
/// holds no read buffer after a whole request, and only the part of a
/// request that is not whole yet. A big answer leaves no big write buffer.
#[test]
fn keep_alive_connections_share_one_read_buffer() {
    let (mut core, port) = new_core(limits());
    let mut inb = vec![0u8; 1 << 18];
    let mut s = connect(port);
    s.write_all(b"GET /a HTTP/1.1\r\nHost: a\r\n\r\n").unwrap();
    let got = collect(&mut core, &mut inb, 1);
    assert_eq!(got.len(), 1);
    let read_buf_capacity = |core: &EventLoop| {
        core.connections
            .iter()
            .next()
            .unwrap()
            .1
            .read_buf
            .capacity()
    };
    assert_eq!(read_buf_capacity(&core), 0, "a whole request left a buffer");
    assert!(core.scratch.capacity() >= READ_ROOM);
    // a big answer: the write buffer is freed once it is written
    let mut out = Vec::new();
    respond_with(&mut out, got[0].id, 200, 0, b"", &vec![b'x'; 200_000]);
    core.run_us(&out, &mut inb, 0).unwrap();
    let mut seen = 0;
    let mut buf = [0u8; 65536];
    while seen < 200_000 {
        seen += s.read(&mut buf).unwrap();
        core.run_us(&[], &mut inb, 0).unwrap();
    }
    for _ in 0..10 {
        core.run_us(&[], &mut inb, 0).unwrap();
    }
    let c = core.connections.iter().next().unwrap().1;
    assert!(
        c.write_buf.capacity() <= KEEP_WRITE_BUFFER,
        "{}",
        c.write_buf.capacity()
    );
    // a request in two parts: only the first part is kept, then nothing
    let part = b"GET /b HTTP/1.1\r\nHo";
    s.write_all(part).unwrap();
    let end = Instant::now() + Duration::from_secs(2);
    while read_buf_capacity(&core) == 0 && Instant::now() < end {
        core.run_us(&[], &mut inb, 1000).unwrap();
    }
    let c = core.connections.iter().next().unwrap().1;
    assert_eq!(
        (c.read_len - c.read_pos, c.read_buf.capacity()),
        (part.len(), part.len())
    );
    s.write_all(b"st: x\r\n\r\nGET /c HTTP/1.1\r\nHost: a\r\n\r\n")
        .unwrap();
    let got = collect(&mut core, &mut inb, 2);
    let targets: Vec<&str> = got.iter().map(|r| r.target.as_str()).collect();
    assert_eq!(targets, ["/b", "/c"]);
    assert_eq!(read_buf_capacity(&core), 0);
}

#[test]
fn a_request_and_a_close_in_one_go_end_the_connection() {
    // The bytes and the close can come in one event. The read takes the
    // bytes and must still see the close, which no later event reports.
    let (mut core, port) = new_core(limits());
    let mut inb = vec![0u8; 1 << 18];
    let mut s = connect(port);
    s.write_all(b"GET /a HTTP/1.1\r\nHost: a\r\n\r\n").unwrap();
    s.shutdown(std::net::Shutdown::Write).unwrap();
    // The close can also bring the request's RequestGone in the same batch
    // (on Windows it does); the answer still goes out.
    let got: Vec<_> = collect(&mut core, &mut inb, 1)
        .into_iter()
        .filter(|r| r.kind() == 0)
        .collect();
    assert_eq!(got.len(), 1);
    let mut out = Vec::new();
    respond_with(&mut out, got[0].id, 200, 0, b"", b"ok");
    core.run_us(&out, &mut inb, 0).unwrap();
    let end = Instant::now() + Duration::from_secs(2);
    while !core.connections.is_empty() && Instant::now() < end {
        core.run_us(&[], &mut inb, 1000).unwrap();
    }
    assert!(core.connections.is_empty(), "the connection stayed open");
    let mut answer = Vec::new();
    s.read_to_end(&mut answer).unwrap();
    let answer = String::from_utf8_lossy(&answer);
    assert!(answer.starts_with("HTTP/1.1 200 OK\r\n"), "{answer:?}");
    assert!(answer.ends_with("\r\n\r\nok"), "{answer:?}");
}

#[test]
fn part_of_a_request_and_a_close_end_the_connection() {
    // No answer goes out here to make the loop read again: the read that
    // takes the bytes must see the close itself.
    let (mut core, port) = new_core(limits());
    let mut inb = vec![0u8; 1 << 18];
    let mut s = connect(port);
    // First a whole request on the connection, so the bytes below come to
    // a connection the loop already waits on, in one event.
    s.write_all(b"GET /a HTTP/1.1\r\nHost: a\r\n\r\n").unwrap();
    let got = collect(&mut core, &mut inb, 1);
    assert_eq!(got.len(), 1);
    let mut out = Vec::new();
    respond_with(&mut out, got[0].id, 200, 0, b"", b"ok");
    core.run_us(&out, &mut inb, 0).unwrap();
    let mut answer = Vec::new();
    let mut buf = [0u8; 1024];
    while !answer.ends_with(b"ok") {
        let read = s.read(&mut buf).unwrap();
        assert!(read > 0, "closed before the answer");
        answer.extend_from_slice(&buf[..read]);
    }
    for _ in 0..5 {
        core.run_us(&[], &mut inb, 0).unwrap();
    }
    s.write_all(b"GET /b HTTP/1.1\r\nHo").unwrap();
    s.shutdown(std::net::Shutdown::Write).unwrap();
    std::thread::sleep(Duration::from_millis(50));
    s.set_nonblocking(true).unwrap();
    let end = Instant::now() + Duration::from_secs(2);
    let closed = loop {
        core.run_us(&[], &mut inb, 1000).unwrap();
        match s.read(&mut buf) {
            Ok(0) => break true,
            Ok(_) => {}
            Err(e) if e.kind() == std::io::ErrorKind::WouldBlock => {}
            Err(_) => break true,
        }
        if Instant::now() > end {
            break false;
        }
    };
    assert!(closed, "the connection stayed open");
    assert!(core.connections.is_empty());
}

#[cfg(unix)]
mod unix_socket {
    use super::*;
    use std::os::unix::net::UnixStream as StdUnixStream;
    use std::path::PathBuf;

    fn socket_path(name: &str) -> PathBuf {
        std::env::temp_dir().join(format!("rh_loop_{}_{name}.sock", std::process::id()))
    }

    /// Runs the test app on a thread over a Unix domain socket at `path`.
    fn serve_unix(path: &std::path::Path) {
        let _ = std::fs::remove_file(path);
        let listener = listener::bind_unix(path, false).unwrap();
        let mut core =
            EventLoop::new(listener, Endpoint::Unix(path.to_path_buf()), limits()).unwrap();
        std::thread::spawn(move || {
            let mut inb = vec![0u8; 1 << 18];
            let mut out = Vec::new();
            loop {
                turn(&mut core, &mut inb, &mut out, 1000);
            }
        });
    }

    fn connect_unix(path: &std::path::Path) -> StdUnixStream {
        let s = StdUnixStream::connect(path).unwrap();
        s.set_read_timeout(Some(Duration::from_secs(3))).unwrap();
        s
    }

    #[test]
    fn answers_keep_alive_requests() {
        let path = socket_path("answers");
        serve_unix(&path);
        let mut s = connect_unix(&path);
        s.write_all(b"GET /one HTTP/1.1\r\nHost: a\r\n\r\n")
            .unwrap();
        s.write_all(
            b"POST /two HTTP/1.1\r\nHost: a\r\ncontent-length: 2\r\nConnection: close\r\n\r\nhi",
        )
        .unwrap();
        let mut out = Vec::new();
        let _ = s.read_to_end(&mut out);
        let out = String::from_utf8_lossy(&out);
        assert_eq!(out.matches("HTTP/1.1 200 OK\r\n").count(), 2, "{out:?}");
        assert!(out.contains("\r\n\r\n/one"), "{out:?}");
        assert!(out.ends_with("\r\n\r\n/twohi"), "{out:?}");
    }

    #[test]
    fn reports_the_peer_as_all_zeros() {
        let path = socket_path("peer");
        let _ = std::fs::remove_file(&path);
        let listener = listener::bind_unix(&path, false).unwrap();
        let mut core = EventLoop::new(listener, Endpoint::Unix(path.clone()), limits()).unwrap();
        let mut inb = vec![0u8; 1 << 16];
        let mut s = connect_unix(&path);
        s.write_all(b"GET /p HTTP/1.1\r\nHost: a\r\n\r\n").unwrap();
        let end = Instant::now() + Duration::from_secs(5);
        let request = loop {
            let n = core.run_us(&[], &mut inb, 1000).unwrap();
            if let Some(r) = records(&inb[..n]).into_iter().find(|r| r.kind() == 0) {
                break r;
            }
            assert!(Instant::now() < end, "no request");
        };
        assert_eq!(request.code, 0, "the peer port");
        core.stop();
    }

    #[test]
    fn upgrades_a_websocket() {
        let path = socket_path("ws");
        serve_unix(&path);
        let (mut ws, _) = tungstenite::client("ws://localhost/ws", connect_unix(&path)).unwrap();
        ws.send(tungstenite::Message::text("ping")).unwrap();
        assert_eq!(ws.read().unwrap(), tungstenite::Message::text("ping"));
    }

    #[test]
    fn stopping_removes_the_socket_file() {
        let path = socket_path("stop");
        let _ = std::fs::remove_file(&path);
        let listener = listener::bind_unix(&path, false).unwrap();
        let mut core = EventLoop::new(listener, Endpoint::Unix(path.clone()), limits()).unwrap();
        assert_eq!(core.port(), 0);
        assert!(std::fs::symlink_metadata(&path).is_ok());
        core.stop();
        assert!(std::fs::symlink_metadata(&path).is_err());
    }
}

/// Runs the loop for `wait` and returns every record it gives.
fn records_for(core: &mut EventLoop, inb: &mut [u8], wait: Duration) -> Vec<Rec> {
    let end = Instant::now() + wait;
    let mut all = Vec::new();
    while Instant::now() < end {
        let n = core.run_us(&[], inb, 1000).unwrap();
        all.extend(records(&inb[..n]));
    }
    all
}

#[test]
fn a_client_that_leaves_while_its_request_waits_is_reported_once() {
    // Dart can then stop a handler whose answer no one will read.
    let (mut core, port) = new_core(limits());
    let mut inb = vec![0u8; 1 << 18];
    let s = connect(port);
    (&s).write_all(b"GET /slow HTTP/1.1\r\nHost: a\r\n\r\n")
        .unwrap();
    let request = collect(&mut core, &mut inb, 1)[0].clone();
    assert_eq!(request.kind(), 0);

    drop(s);
    let later = records_for(&mut core, &mut inb, Duration::from_millis(300));

    let gone: Vec<_> = later.iter().filter(|r| r.kind() == REQUEST_GONE).collect();
    assert_eq!(gone.len(), 1, "{later:?}");
    assert_eq!(gone[0].id, request.id);
    // A late answer for it is dropped quietly.
    let mut out = Vec::new();
    respond_with(&mut out, request.id, 200, 0, b"", b"late");
    core.run_us(&out, &mut inb, 0).unwrap();
}

#[test]
fn an_answered_request_is_not_reported_gone() {
    let (mut core, port) = new_core(limits());
    let mut inb = vec![0u8; 1 << 18];
    let s = connect(port);
    (&s).write_all(b"GET /a HTTP/1.1\r\nHost: a\r\n\r\n")
        .unwrap();
    let request = collect(&mut core, &mut inb, 1)[0].clone();
    let mut out = Vec::new();
    respond_with(&mut out, request.id, 200, 0, b"", b"ok");
    core.run_us(&out, &mut inb, 0).unwrap();

    drop(s);
    let later = records_for(&mut core, &mut inb, Duration::from_millis(200));

    assert!(later.iter().all(|r| r.kind() != REQUEST_GONE), "{later:?}");
}

/// Starts a streamed answer to `request`, sends "ab", closes the client's
/// writing side, and returns the records that follow and the client.
fn leave_a_stream(request: &[u8], lines: &[u8]) -> (Vec<Rec>, u64, EventLoop, StdStream) {
    let (mut core, port) = new_core(limits());
    let mut inb = vec![0u8; 1 << 18];
    let s = connect(port);
    (&s).write_all(request).unwrap();
    let request = collect(&mut core, &mut inb, 1)[0].clone();
    let mut out = Vec::new();
    let first = [&1u64.to_le_bytes()[..], b"ab"].concat();
    respond_with(&mut out, request.id, 200, 6, lines, &first);
    core.run_us(&out, &mut inb, 0).unwrap();
    s.shutdown(std::net::Shutdown::Write).unwrap();
    let later = records_for(&mut core, &mut inb, Duration::from_millis(300));
    (later, request.id, core, s)
}

#[test]
fn a_client_that_leaves_a_quiet_stream_is_reported_once() {
    // The stream has nothing to send, so no write would notice.
    for request in [
        &b"GET /events HTTP/1.1\r\nHost: a\r\n\r\n"[..],
        b"GET /events HTTP/1.1\r\nHost: a\r\nConnection: close\r\n\r\n",
    ] {
        let (later, id, _core, _s) = leave_a_stream(request, b"");

        let gone: Vec<_> = later.iter().filter(|r| r.kind() == REQUEST_GONE).collect();
        assert_eq!(gone.len(), 1, "{later:?}");
        assert_eq!(gone[0].id, id);
    }
}

#[test]
fn a_stream_of_known_length_goes_on_for_a_client_that_only_stopped_writing() {
    let (later, _, mut core, mut s) = leave_a_stream(
        b"GET /file HTTP/1.1\r\nHost: a\r\n\r\n",
        b"content-length: 5\r\n",
    );
    assert!(later.iter().all(|r| r.kind() != REQUEST_GONE), "{later:?}");

    let mut inb = vec![0u8; 1 << 18];
    let mut out = Vec::new();
    respond_with(&mut out, 1, 0, 7, b"", b"cde");
    respond_with(&mut out, 1, 0, 8, b"", b"");
    core.run_us(&out, &mut inb, 0).unwrap();
    records_for(&mut core, &mut inb, Duration::from_millis(100));
    let mut body = String::new();
    s.read_to_string(&mut body).unwrap();
    assert!(body.ends_with("\r\n\r\nabcde"), "{body:?}");
}

// ---- TLS ------------------------------------------------------------------

/// A self-signed certificate for `localhost`: (certificate PEM, key PEM,
/// certificate DER).
fn self_signed() -> (String, String, Vec<u8>) {
    let certified = rcgen::generate_simple_self_signed(vec!["localhost".into()]).unwrap();
    (
        certified.cert.pem(),
        certified.signing_key.serialize_pem(),
        certified.cert.der().to_vec(),
    )
}

/// Like [`serve`], with TLS. Returns the port, the log and the DER of the
/// certificate to trust.
fn serve_tls(lim: Limits) -> (u16, Arc<Mutex<Vec<Rec>>>, Vec<u8>) {
    let (certificate, key, der) = self_signed();
    let (mut core, port) = new_core(lim);
    core.set_tls(crate::tls::server_config(certificate.as_bytes(), key.as_bytes()).unwrap());
    let log = Arc::new(Mutex::new(Vec::new()));
    let seen = log.clone();
    std::thread::spawn(move || {
        let mut inb = vec![0u8; 1 << 18];
        let mut out = Vec::new();
        loop {
            for r in turn(&mut core, &mut inb, &mut out, 1000) {
                if r.kind() != 0 {
                    seen.lock().unwrap().push(r);
                }
            }
        }
    });
    (port, log, der)
}

type TlsClient = rustls::StreamOwned<rustls::ClientConnection, StdStream>;

/// A TLS client for `localhost` on `port` that trusts `der` and offers
/// `alpn`.
fn tls_client(port: u16, der: &[u8], alpn: &[&[u8]]) -> TlsClient {
    let mut roots = rustls::RootCertStore::empty();
    roots
        .add(rustls::pki_types::CertificateDer::from(der.to_vec()))
        .unwrap();
    #[allow(deprecated)]
    let provider = rustls::crypto::ring::default_provider();
    let mut config = rustls::ClientConfig::builder_with_provider(Arc::new(provider))
        .with_safe_default_protocol_versions()
        .unwrap()
        .with_root_certificates(roots)
        .with_no_client_auth();
    config.alpn_protocols = alpn.iter().map(|p| p.to_vec()).collect();
    let name = rustls::pki_types::ServerName::try_from("localhost").unwrap();
    let connection = rustls::ClientConnection::new(Arc::new(config), name).unwrap();
    rustls::StreamOwned::new(connection, connect(port))
}

fn tls_limits() -> Limits {
    Limits {
        body: 1 << 20,
        multipart: 1 << 20,
        ..limits()
    }
}

#[test]
fn a_tls_request_is_answered_and_closed_with_close_notify() {
    let (port, _, der) = serve_tls(tls_limits());
    let mut client = tls_client(port, &der, &[b"http/1.1"]);

    client
        .write_all(b"GET /hello HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n")
        .unwrap();
    let mut answer = Vec::new();
    // Ok, not UnexpectedEof: the server sent close_notify before closing.
    client.read_to_end(&mut answer).unwrap();

    let answer = String::from_utf8_lossy(&answer);
    assert!(answer.starts_with("HTTP/1.1 200 OK\r\n"), "{answer:?}");
    assert!(answer.ends_with("\r\n\r\n/hello"), "{answer:?}");
    assert_eq!(client.conn.alpn_protocol(), Some(&b"http/1.1"[..]));
}

#[test]
fn a_tls_connection_serves_several_requests_and_big_answers() {
    let (port, _, der) = serve_tls(tls_limits());
    let mut client = tls_client(port, &der, &[]);
    let body = vec![b'x'; 600_000];

    for round in 0..3 {
        let head = format!(
            "POST /big{round} HTTP/1.1\r\nHost: localhost\r\nContent-Length: {}\r\n\r\n",
            body.len()
        );
        client.write_all(head.as_bytes()).unwrap();
        client.write_all(&body).unwrap();
        let expected = [format!("/big{round}").as_bytes(), &body].concat();
        let answer = read_answer(&mut client, expected.len());
        assert!(answer.starts_with(b"HTTP/1.1 200 OK\r\n"));
        assert!(answer.ends_with(&expected), "round {round}");
    }
}

/// Reads one answer whose body is `body_len` bytes.
fn read_answer(client: &mut TlsClient, body_len: usize) -> Vec<u8> {
    let mut answer = Vec::new();
    let mut chunk = [0u8; 64 * 1024];
    loop {
        let read = client.read(&mut chunk).unwrap();
        assert!(read > 0, "closed early");
        answer.extend_from_slice(&chunk[..read]);
        if let Some(end) = answer.windows(4).position(|w| w == b"\r\n\r\n")
            && answer.len() >= end + 4 + body_len
        {
            return answer;
        }
    }
}

#[test]
fn plain_http_on_a_tls_port_gets_no_answer() {
    let (port, _, _) = serve_tls(tls_limits());

    let answer = send(port, b"GET / HTTP/1.1\r\nHost: localhost\r\n\r\n");

    assert!(!answer.contains("HTTP/1.1"), "{answer:?}");
}

#[test]
fn a_client_that_does_not_trust_the_certificate_gets_no_answer() {
    let (port, _, _) = serve_tls(tls_limits());
    let (_, _, other) = self_signed();
    let mut client = tls_client(port, &other, &[]);

    let sent = client.write_all(b"GET / HTTP/1.1\r\nHost: localhost\r\n\r\n");
    let mut answer = Vec::new();
    let read = client.read_to_end(&mut answer);

    assert!(sent.is_err() || read.is_err(), "the handshake succeeded");
}

#[test]
fn websocket_messages_both_ways_over_tls() {
    let (port, _, der) = serve_tls(tls_limits());
    let client = tls_client(port, &der, &[]);
    let (mut ws, res) = tungstenite::client(format!("ws://localhost:{port}/ws"), client).unwrap();
    assert_eq!(res.status(), 101);

    ws.send(tungstenite::Message::text("over tls")).unwrap();

    assert_eq!(ws.read().unwrap(), tungstenite::Message::text("over tls"));
}

// ---- HTTP/2 -----------------------------------------------------------------

/// Runs `future` on a current-thread tokio runtime (tests only).
fn block_on<F: std::future::Future>(future: F) -> F::Output {
    tokio::runtime::Builder::new_current_thread()
        .enable_all()
        .build()
        .unwrap()
        .block_on(future)
}

/// An h2 client over `io`; its connection runs on the test's runtime.
async fn h2_client<T>(io: T) -> ::h2::client::SendRequest<bytes::Bytes>
where
    T: tokio::io::AsyncRead + tokio::io::AsyncWrite + Unpin + Send + 'static,
{
    let (client, connection) = ::h2::client::handshake(io).await.unwrap();
    tokio::spawn(async move {
        let _ = connection.await;
    });
    client
}

/// Sends one request and reads the whole answer: status, headers, body.
async fn h2_send(
    client: &mut ::h2::client::SendRequest<bytes::Bytes>,
    method: &str,
    path: &str,
    body: &[u8],
) -> (u16, http::HeaderMap, Vec<u8>) {
    let request = http::Request::builder()
        .method(method)
        .uri(format!("http://localhost{path}"))
        .body(())
        .unwrap();
    let mut ready = client.clone().ready().await.unwrap();
    let (answer, mut send) = ready.send_request(request, body.is_empty()).unwrap();
    if !body.is_empty() {
        let mut left = bytes::Bytes::copy_from_slice(body);
        while !left.is_empty() {
            send.reserve_capacity(left.len());
            let room = std::future::poll_fn(|cx| send.poll_capacity(cx))
                .await
                .unwrap()
                .unwrap();
            let chunk = left.split_to(room.min(left.len()));
            send.send_data(chunk, left.is_empty()).unwrap();
        }
    }
    let answer = answer.await.unwrap();
    let status = answer.status().as_u16();
    let headers = answer.headers().clone();
    let mut stream = answer.into_body();
    let mut body = Vec::new();
    while let Some(chunk) = stream.data().await {
        let chunk = chunk.unwrap();
        let _ = stream.flow_control().release_capacity(chunk.len());
        body.extend_from_slice(&chunk);
    }
    (status, headers, body)
}

#[test]
fn prior_knowledge_h2c_serves_concurrent_requests_on_one_connection() {
    let (port, _) = serve(tls_limits());
    block_on(async move {
        let socket = tokio::net::TcpStream::connect(("127.0.0.1", port))
            .await
            .unwrap();
        let client = h2_client(socket).await;

        let answers = futures_join3(
            h2_send(&mut client.clone(), "GET", "/one", b""),
            h2_send(&mut client.clone(), "GET", "/two", b""),
            h2_send(&mut client.clone(), "GET", "/three", b""),
        )
        .await;

        for ((status, headers, body), path) in answers.into_iter().zip(["/one", "/two", "/three"]) {
            assert_eq!(status, 200);
            assert_eq!(body, path.as_bytes());
            assert_eq!(headers["content-length"], path.len().to_string().as_str());
            assert!(headers.contains_key("date"));
        }
    });
}

#[test]
fn h2_lowercase_methods_get_501_and_the_connection_goes_on() {
    let (port, _) = serve(tls_limits());
    block_on(async move {
        let socket = tokio::net::TcpStream::connect(("127.0.0.1", port))
            .await
            .unwrap();
        let mut client = h2_client(socket).await;

        let (status, _, body) = h2_send(&mut client, "get", "/lower", b"").await;
        assert_eq!(status, 501);
        assert_eq!(body, b"");

        let (status, _, body) = h2_send(&mut client, "GET", "/upper", b"").await;
        assert_eq!(status, 200);
        assert_eq!(body, b"/upper");
    });
}

/// Awaits three futures together on one task.
async fn futures_join3<A, B, C>(a: A, b: B, c: C) -> Vec<A::Output>
where
    A: std::future::Future,
    B: std::future::Future<Output = A::Output>,
    C: std::future::Future<Output = A::Output>,
{
    let (mut a, mut b, mut c) = (Box::pin(a), Box::pin(b), Box::pin(c));
    let mut out: [Option<A::Output>; 3] = [None, None, None];
    std::future::poll_fn(|cx| {
        use std::task::Poll;
        if out[0].is_none()
            && let Poll::Ready(v) = a.as_mut().poll(cx)
        {
            out[0] = Some(v);
        }
        if out[1].is_none()
            && let Poll::Ready(v) = b.as_mut().poll(cx)
        {
            out[1] = Some(v);
        }
        if out[2].is_none()
            && let Poll::Ready(v) = c.as_mut().poll(cx)
        {
            out[2] = Some(v);
        }
        if out.iter().all(Option::is_some) {
            Poll::Ready(())
        } else {
            Poll::Pending
        }
    })
    .await;
    out.into_iter().map(Option::unwrap).collect()
}

#[test]
fn h2_is_chosen_over_tls_through_alpn() {
    let (port, _, der) = serve_tls(tls_limits());
    block_on(async move {
        let mut roots = rustls::RootCertStore::empty();
        roots
            .add(rustls::pki_types::CertificateDer::from(der))
            .unwrap();
        #[allow(deprecated)]
        let provider = rustls::crypto::ring::default_provider();
        let mut config = rustls::ClientConfig::builder_with_provider(Arc::new(provider))
            .with_safe_default_protocol_versions()
            .unwrap()
            .with_root_certificates(roots)
            .with_no_client_auth();
        config.alpn_protocols = vec![b"h2".to_vec(), b"http/1.1".to_vec()];
        let socket = tokio::net::TcpStream::connect(("127.0.0.1", port))
            .await
            .unwrap();
        let name = rustls::pki_types::ServerName::try_from("localhost").unwrap();
        let tls = tokio_rustls::TlsConnector::from(Arc::new(config))
            .connect(name, socket)
            .await
            .unwrap();
        assert_eq!(tls.get_ref().1.alpn_protocol(), Some(&b"h2"[..]));
        let mut client = h2_client(tls).await;

        let (status, _, body) = h2_send(&mut client, "GET", "/secure", b"").await;

        assert_eq!(status, 200);
        assert_eq!(body, b"/secure");
    });
}

#[test]
fn h2_uploads_and_answers_big_bodies_through_flow_control() {
    let (port, _) = serve(tls_limits());
    let body: Vec<u8> = (0..300_000u32).map(|i| (i % 251) as u8).collect();
    block_on(async move {
        let socket = tokio::net::TcpStream::connect(("127.0.0.1", port))
            .await
            .unwrap();
        let mut client = h2_client(socket).await;

        let (status, _, answer) = h2_send(&mut client, "POST", "/echo", &body).await;

        assert_eq!(status, 200);
        assert_eq!(answer, [&b"/echo"[..], &body].concat());
    });
}

/// Starts a POST on `client` and sends `body` without ending the stream.
/// Stops sending if the server resets the stream.
async fn h2_start_body(
    client: &::h2::client::SendRequest<bytes::Bytes>,
    path: &str,
    body: &[u8],
) -> (::h2::client::ResponseFuture, ::h2::SendStream<bytes::Bytes>) {
    let request = http::Request::builder()
        .method("POST")
        .uri(format!("http://localhost{path}"))
        .body(())
        .unwrap();
    let mut ready = client.clone().ready().await.unwrap();
    let (answer, mut send) = ready.send_request(request, false).unwrap();
    let mut left = bytes::Bytes::copy_from_slice(body);
    while !left.is_empty() {
        send.reserve_capacity(left.len());
        let Some(Ok(room)) = std::future::poll_fn(|cx| send.poll_capacity(cx)).await else {
            break;
        };
        let chunk = left.split_to(room.min(left.len()));
        if send.send_data(chunk, false).is_err() {
            break;
        }
    }
    (answer, send)
}

#[test]
fn h2_a_stalled_request_body_gets_408_and_the_connection_goes_on() {
    let (port, _) = serve(tls_limits());
    block_on(async move {
        let socket = tokio::net::TcpStream::connect(("127.0.0.1", port))
            .await
            .unwrap();
        let mut client = h2_client(socket).await;
        let (answer, _send) = h2_start_body(&client, "/stalled", b"half a body").await;

        let answer = tokio::time::timeout(Duration::from_secs(3), answer)
            .await
            .expect("the stalled stream was never answered")
            .unwrap();

        assert_eq!(answer.status().as_u16(), 408);
        let (status, _, body) = h2_send(&mut client, "GET", "/after", b"").await;
        assert_eq!(status, 200);
        assert_eq!(body, b"/after");
    });
}

#[test]
fn h2_a_body_trickled_below_the_minimum_rate_gets_408() {
    let (port, _) = serve(rate_limits());
    block_on(async move {
        let socket = tokio::net::TcpStream::connect(("127.0.0.1", port))
            .await
            .unwrap();
        let client = h2_client(socket).await;
        let (answer, mut send) = h2_start_body(&client, "/slow", b"x").await;
        let started = Instant::now();
        tokio::spawn(async move {
            loop {
                tokio::time::sleep(Duration::from_millis(100)).await;
                if send
                    .send_data(bytes::Bytes::from_static(b"x"), false)
                    .is_err()
                {
                    break;
                }
            }
        });
        let answer = tokio::time::timeout(Duration::from_secs(5), answer)
            .await
            .expect("no answer");

        assert_eq!(answer.unwrap().status().as_u16(), 408);
        assert!(
            started.elapsed() < Duration::from_secs(2),
            "{:?}",
            started.elapsed()
        );
    });
}

#[test]
fn h2_bodies_buffered_across_streams_are_capped_per_connection() {
    let body_limit = 4 << 20;
    let (port, _) = serve(Limits {
        body: body_limit,
        multipart: body_limit,
        body_timeout: Duration::from_secs(10),
        ..limits()
    });
    let part = vec![7u8; 3 << 20];
    block_on(async move {
        let socket = tokio::net::TcpStream::connect(("127.0.0.1", port))
            .await
            .unwrap();
        let mut client = h2_client(socket).await;
        let mut open = Vec::new();
        // Six streams of 3 MiB each pass the 16 MiB buffer of the
        // connection: the sixth is refused, the first five wait.
        for _ in 0..6 {
            open.push(h2_start_body(&client, "/part", &part).await);
        }
        let (refused, _send) = open.pop().unwrap();

        let refused = tokio::time::timeout(Duration::from_secs(5), refused)
            .await
            .expect("the stream over the buffer was not refused");

        let reason = refused.unwrap_err().reason();
        assert_eq!(reason, Some(::h2::Reason::REFUSED_STREAM));
        let (status, _, _) = h2_send(&mut client, "POST", "/small", b"fits").await;
        assert_eq!(status, 200);
        drop(open);
    });
}

#[test]
fn h2_streamed_answers_arrive_and_report_progress() {
    let (port, log) = serve(tls_limits());
    block_on(async move {
        let socket = tokio::net::TcpStream::connect(("127.0.0.1", port))
            .await
            .unwrap();
        let mut client = h2_client(socket).await;

        let (status, headers, body) = h2_send(&mut client, "GET", "/stream", b"").await;

        assert_eq!(status, 200);
        assert_eq!(body, b"abcde");
        assert!(!headers.contains_key("content-length"));
    });
    wait_for(&log, |r| r.kind() == STREAM_SENT);
}

#[test]
fn an_h2_client_that_cancels_a_waiting_request_is_reported() {
    let (port, log) = serve(tls_limits());
    block_on(async move {
        let socket = tokio::net::TcpStream::connect(("127.0.0.1", port))
            .await
            .unwrap();
        let client = h2_client(socket).await;
        let request = http::Request::builder()
            .uri("http://localhost/never")
            .body(())
            .unwrap();
        let mut ready = client.ready().await.unwrap();
        let (answer, mut send) = ready.send_request(request, true).unwrap();
        tokio::time::sleep(std::time::Duration::from_millis(100)).await;

        send.send_reset(::h2::Reason::CANCEL);
        drop(answer);
        tokio::time::sleep(std::time::Duration::from_millis(100)).await;
    });
    wait_for(&log, |r| r.kind() == REQUEST_GONE);
}

#[test]
fn an_h2_body_over_the_limit_gets_413() {
    let (port, _) = serve(limits());
    block_on(async move {
        let socket = tokio::net::TcpStream::connect(("127.0.0.1", port))
            .await
            .unwrap();
        let mut client = h2_client(socket).await;

        let (status, _, _) = h2_send(&mut client, "POST", "/big", &[b'x'; 100]).await;

        assert_eq!(status, 413);
    });
}

#[test]
fn h2_answers_dart_asked_to_gzip_are_gzipped() {
    let (port, _) = serve(tls_limits());
    block_on(async move {
        let socket = tokio::net::TcpStream::connect(("127.0.0.1", port))
            .await
            .unwrap();
        let mut client = h2_client(socket).await;

        let (status, headers, body) = h2_send(&mut client, "GET", "/zip", b"").await;

        assert_eq!(status, 200);
        assert_eq!(headers["content-encoding"], "gzip");
        let mut plain = String::new();
        flate2::read::GzDecoder::new(&body[..])
            .read_to_string(&mut plain)
            .unwrap();
        assert_eq!(plain, "hello ".repeat(100));
    });
}

/// The preface and an empty SETTINGS frame: all an h2 client must send.
const H2_HELLO: &[u8] = b"PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n\0\0\0\x04\0\0\0\0\0";

/// Runs the loop until it has one HTTP/2 connection past its handshake.
fn h2_hello(core: &mut EventLoop, inb: &mut [u8], port: u16, hello: &[u8]) -> StdStream {
    let mut s = connect(port);
    s.write_all(hello).unwrap();
    for _ in 0..20 {
        core.run_us(&[], inb, 5000).unwrap();
    }
    assert_eq!(core.http2.len(), 1);
    s
}

/// The server says goodbye after the idle timeout, but the client neither
/// answers nor closes: it is dropped, so it can't hold a slot for ever.
#[test]
fn a_silent_h2_client_is_dropped_after_the_idle_timeout() {
    // One that never finishes its handshake counts as silent too.
    for hello in [H2_HELLO, crate::h2::PREFACE] {
        let (mut core, port) = new_core(limits());
        let mut inb = vec![0u8; 1 << 18];
        let _client = h2_hello(&mut core, &mut inb, port, hello);

        after(&mut core, &mut inb, IDLE + Duration::from_secs(1));
        assert_eq!(core.http2.len(), 1, "it gets time to close");
        after(&mut core, &mut inb, IDLE + SEND_WAIT / 2);
        assert_eq!(core.http2.len(), 1, "it gets time to close");

        after(
            &mut core,
            &mut inb,
            IDLE + SEND_WAIT + Duration::from_secs(2),
        );
        assert_eq!(core.http2.len(), 0);
        assert_eq!(core.open_connections(), 0);
    }
}

/// A graceful shutdown does not wait for ever for a silent client.
#[test]
fn a_silent_h2_client_does_not_hold_up_a_drain() {
    let (mut core, port) = new_core(limits());
    let mut inb = vec![0u8; 1 << 18];
    let _client = h2_hello(&mut core, &mut inb, port, H2_HELLO);
    core.start_drain();
    after(&mut core, &mut inb, SEND_WAIT / 2);
    assert!(!core.take_drained());

    after(&mut core, &mut inb, SEND_WAIT + Duration::from_secs(1));

    assert!(core.take_drained());
}

/// A `GET` for `/` on stream `id`, with static table entries only.
fn h2_get(id: u8) -> Vec<u8> {
    // :method GET, :scheme http, :path /, :authority a
    let block = [0x82, 0x86, 0x84, 0x41, 1, b'a'];
    let mut frame = vec![0, 0, block.len() as u8, 1, 5, 0, 0, 0, id];
    frame.extend_from_slice(&block);
    frame
}

/// The preface and a SETTINGS frame with an initial window of 0: the client
/// takes no answer body.
fn h2_hello_without_window() -> Vec<u8> {
    let mut hello = crate::h2::PREFACE.to_vec();
    hello.extend_from_slice(&[0, 0, 6, 4, 0, 0, 0, 0, 0, 0, 4, 0, 0, 0, 0]);
    hello
}

/// An h2 client that takes nothing of its answers for SEND_WAIT gets a
/// reset, so it can't keep them in memory. Dart's stream ends.
#[test]
fn h2_answers_to_a_client_that_does_not_read_time_out() {
    let (mut core, port) = new_core(limits());
    let mut inb = vec![0u8; 1 << 18];
    let mut client = h2_hello(&mut core, &mut inb, port, &h2_hello_without_window());
    client.write_all(&h2_get(1)).unwrap();
    client.write_all(&h2_get(3)).unwrap();
    let requests = collect(&mut core, &mut inb, 2);
    let mut out = Vec::new();
    respond_with(&mut out, requests[0].id, 200, 0, b"", b"whole");
    let mut streamed = 7u64.to_le_bytes().to_vec();
    streamed.extend_from_slice(b"part");
    respond_with(&mut out, requests[1].id, 200, 6, b"", &streamed);
    core.run_us(&out, &mut inb, 0).unwrap();

    let early = after(&mut core, &mut inb, SEND_WAIT / 2);
    assert!(early.is_empty(), "too early");
    assert!(core.http2.has_stream(7));

    let got = after(&mut core, &mut inb, SEND_WAIT + Duration::from_secs(1));
    assert_eq!((got[0].id, got[0].kind()), (7, STREAM_GONE));
    assert!(!core.http2.has_stream(7));
}

/// The time to take an answer starts when there is something to take: an
/// event after a long silence is not late.
#[test]
fn an_h2_stream_may_stay_quiet_longer_than_a_send_may_wait() {
    let (mut core, port) = new_core(limits());
    let mut inb = vec![0u8; 1 << 18];
    let mut client = h2_hello(&mut core, &mut inb, port, &h2_hello_without_window());
    client.write_all(&h2_get(1)).unwrap();
    let request = collect(&mut core, &mut inb, 1).pop().unwrap();
    let mut out = Vec::new();
    respond_with(&mut out, request.id, 200, 6, b"", &7u64.to_le_bytes());
    core.run_us(&out, &mut inb, 0).unwrap();
    assert!(after(&mut core, &mut inb, 2 * SEND_WAIT).is_empty());

    let mut part = Vec::new();
    respond_with(&mut part, 7, 0, 7, b"", b"event");
    core.respond(&part);
    let got = after(&mut core, &mut inb, 2 * SEND_WAIT + Duration::from_secs(1));

    assert!(got.is_empty());
    assert!(core.http2.has_stream(7));
}

/// The `host` header of an h2 request may only repeat its `:authority`.
#[test]
fn an_h2_request_that_names_two_hosts_gets_400() {
    let (port, log) = serve(tls_limits());
    block_on(async move {
        let socket = tokio::net::TcpStream::connect(("127.0.0.1", port))
            .await
            .unwrap();
        let client = h2_client(socket).await;
        for (authority, hosts, expected) in [
            ("a.example", vec![], 200),
            ("a.example", vec!["A.example"], 200),
            ("a.example", vec!["b.example"], 400),
            ("a.example", vec!["a.example", "a.example"], 400),
            ("a.example", vec!["a.example", "b.example"], 400),
            ("user@a.example", vec![], 400),
        ] {
            let mut request =
                http::Request::builder().uri(format!("http://{authority}/{}", hosts.join("+")));
            for host in &hosts {
                request = request.header("host", *host);
            }
            let mut ready = client.clone().ready().await.unwrap();
            let (answer, _) = ready.send_request(request.body(()).unwrap(), true).unwrap();
            let status = answer.await.unwrap().status().as_u16();
            assert_eq!(status, expected, "{authority} {hosts:?}");
        }
    });
    let seen = log.lock().unwrap();
    assert!(seen.iter().all(|r| !r.target.contains("b.example")));
}

mod h2_streams;
mod holds;
