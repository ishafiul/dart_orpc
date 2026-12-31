//! HTTP/2 streams that stay open both ways: streamed request bodies and
//! WebSockets (RFC 8441).

use super::*;
use bytes::{Bytes, BytesMut};

type Client = ::h2::client::SendRequest<Bytes>;
type Log = Arc<Mutex<Vec<Rec>>>;

const REQUEST_BODY: u32 = InboundKind::RequestBody as u32;
const REQUEST_BODY_END: u32 = InboundKind::RequestBodyEnd as u32;

pub(super) const TEXT: u8 = 1;
const BINARY: u8 = 2;
const CLOSE: u8 = 8;
const PING: u8 = 9;
const PONG: u8 = 10;

fn streaming_limits() -> Limits {
    Limits {
        stream_request_bodies: true,
        body_timeout: Duration::from_secs(5),
        ..tls_limits()
    }
}

pub(super) async fn connected(port: u16) -> Client {
    let socket = tokio::net::TcpStream::connect(("127.0.0.1", port))
        .await
        .unwrap();
    // Else Nagle and delayed ACKs make big uploads crawl on Linux.
    socket.set_nodelay(true).unwrap();
    h2_client(socket).await
}

/// Waits, without blocking the client's connection, for a record.
async fn logged(log: &Log, what: impl Fn(&Rec) -> bool) -> Rec {
    for _ in 0..500 {
        if let Some(found) = log.lock().unwrap().iter().find(|r| what(r)) {
            return found.clone();
        }
        tokio::time::sleep(Duration::from_millis(10)).await;
    }
    panic!("no such record");
}

fn received(log: &Log) -> Vec<u8> {
    let log = log.lock().unwrap();
    let chunks = log.iter().filter(|r| r.kind() == REQUEST_BODY);
    chunks.flat_map(|r| r.body.clone()).collect()
}

// ---- Request bodies ---------------------------------------------------------

#[test]
fn a_streamed_h2_body_reaches_dart_before_it_ends() {
    let (port, log) = serve(streaming_limits());
    block_on(async move {
        let client = connected(port).await;
        let (answer, mut send) = h2_start_body(&client, "/upload", b"first").await;

        logged(&log, |r| r.kind() == REQUEST_BODY && r.body == b"first").await;
        // The answer may even come first; the body goes on after it.
        assert_eq!(answer.await.unwrap().status(), 200);
        send.send_data(Bytes::from_static(b" last"), true).unwrap();

        let end = logged(&log, |r| r.kind() == REQUEST_BODY_END).await;
        assert_eq!(end.code, 0);
        assert_eq!(received(&log), b"first last");
    });
}

#[test]
fn a_big_streamed_h2_body_arrives_whole_and_in_order() {
    let (port, log) = serve(streaming_limits());
    let body: Vec<u8> = (0..900_000u32).map(|i| (i % 251) as u8).collect();
    block_on(async move {
        let client = connected(port).await;
        let (_answer, mut send) = h2_start_body(&client, "/upload", &body).await;
        send.send_data(Bytes::new(), true).unwrap();

        let end = logged(&log, |r| r.kind() == REQUEST_BODY_END).await;

        assert_eq!(end.code, 0);
        assert!(received(&log) == body, "the body changed on the way");
    });
}

#[test]
fn a_streamed_h2_body_over_the_limit_ends_with_413() {
    let (port, log) = serve(Limits {
        body: 10,
        ..streaming_limits()
    });
    block_on(async move {
        let mut client = connected(port).await;
        let (_answer, mut send) = h2_start_body(&client, "/never", b"12345678").await;
        logged(&log, |r| r.kind() == REQUEST_BODY).await;
        send.send_data(Bytes::from_static(b"9abc"), false).unwrap();

        let end = logged(&log, |r| r.kind() == REQUEST_BODY_END).await;

        assert_eq!(end.code, 413);
        assert_eq!(received(&log), b"12345678");
        let (status, _, _) = h2_send(&mut client, "GET", "/after", b"").await;
        assert_eq!(status, 200);
    });
}

#[test]
fn an_h2_body_that_announces_too_much_gets_413_before_dart_sees_it() {
    let (port, log) = serve(streaming_limits());
    block_on(async move {
        let client = connected(port).await;
        let request = http::Request::post("http://localhost/huge")
            .header("content-length", "9999999")
            .body(())
            .unwrap();
        let mut ready = client.ready().await.unwrap();
        let (answer, _send) = ready.send_request(request, false).unwrap();

        assert_eq!(answer.await.unwrap().status(), 413);
        assert!(log.lock().unwrap().is_empty());
    });
}

#[test]
fn a_streamed_h2_body_that_stalls_ends_with_408() {
    let (port, log) = serve(Limits {
        body_timeout: Duration::from_millis(100),
        ..streaming_limits()
    });
    block_on(async move {
        let client = connected(port).await;
        let (_answer, _send) = h2_start_body(&client, "/never", b"half").await;

        let end = logged(&log, |r| r.kind() == REQUEST_BODY_END).await;

        assert_eq!(end.code, 408);
    });
}

#[test]
fn a_reset_streamed_h2_body_reports_the_client_gone_and_then_a_cut_body() {
    let (port, log) = serve(streaming_limits());
    block_on(async move {
        let client = connected(port).await;
        let (_answer, mut send) = h2_start_body(&client, "/never", b"half").await;
        logged(&log, |r| r.kind() == REQUEST_BODY).await;

        send.send_reset(::h2::Reason::CANCEL);

        let end = logged(&log, |r| r.kind() == REQUEST_BODY_END).await;
        assert_eq!(end.code, 400);
        let kinds: Vec<u32> = log.lock().unwrap().iter().map(Rec::kind).collect();
        assert_eq!(kinds, [REQUEST_BODY, REQUEST_GONE, REQUEST_BODY_END]);
    });
}

#[test]
fn a_streamed_h2_body_is_cut_when_the_connection_closes() {
    let (port, log) = serve(streaming_limits());
    let seen = log.clone();
    // The runtime, and with it the connection, ends with this block.
    block_on(async move {
        let client = connected(port).await;
        let _open = h2_start_body(&client, "/never", b"half").await;
        logged(&seen, |r| r.kind() == REQUEST_BODY).await;
    });

    let end = wait_for(&log, |r| r.kind() == REQUEST_BODY_END);

    assert_eq!(end.code, 400);
    wait_for(&log, |r| r.kind() == REQUEST_GONE);
}

#[test]
fn streamed_h2_bodies_share_the_connections_buffer_limit() {
    let body_limit = 4 << 20;
    let (port, log) = serve(Limits {
        body: body_limit,
        multipart: body_limit,
        ..streaming_limits()
    });
    let part = vec![7u8; 3 << 20];
    block_on(async move {
        let client = connected(port).await;
        let mut open = Vec::new();
        for _ in 0..5 {
            open.push(h2_start_body(&client, "/never", &part).await);
        }
        // The sixth body of 3 MiB passes the 16 MiB; its client gets no
        // window for the rest.
        tokio::spawn(async move { h2_start_body(&client, "/never", &part).await });

        let end = logged(&log, |r| r.kind() == REQUEST_BODY_END).await;

        assert_eq!(end.code, 503);
    });
}

// ---- WebSockets -------------------------------------------------------------

/// A client frame, masked with a key of zeros.
fn frame(opcode: u8, payload: &[u8]) -> Bytes {
    let mut out = vec![0x80 | opcode];
    match payload.len() {
        len @ 0..126 => out.push(0x80 | len as u8),
        len @ 126..65_536 => {
            out.push(0xfe);
            out.extend_from_slice(&(len as u16).to_be_bytes());
        }
        len => {
            out.push(0xff);
            out.extend_from_slice(&(len as u64).to_be_bytes());
        }
    }
    out.extend_from_slice(&[0; 4]);
    out.extend_from_slice(payload);
    Bytes::from(out)
}

/// The client's end of a WebSocket.
pub(super) struct Socket {
    send: ::h2::SendStream<Bytes>,
    recv: ::h2::RecvStream,
    unread: BytesMut,
}

impl Socket {
    pub(super) async fn send(&mut self, opcode: u8, payload: &[u8]) {
        let mut left = frame(opcode, payload);
        while !left.is_empty() {
            self.send.reserve_capacity(left.len());
            let room = std::future::poll_fn(|cx| self.send.poll_capacity(cx)).await;
            let chunk = left.split_to(room.unwrap().unwrap().min(left.len()));
            self.send.send_data(chunk, false).unwrap();
        }
    }

    /// Reads until `len` bytes are there. False at the end of the stream.
    async fn fill(&mut self, len: usize) -> bool {
        while self.unread.len() < len {
            let next = tokio::time::timeout(Duration::from_secs(5), self.recv.data());
            let Some(Ok(data)) = next.await.expect("the server went quiet") else {
                return false;
            };
            let _ = self.recv.flow_control().release_capacity(data.len());
            self.unread.extend_from_slice(&data);
        }
        true
    }

    /// The next frame: opcode and payload. None at the end of the stream.
    pub(super) async fn next(&mut self) -> Option<(u8, Vec<u8>)> {
        if !self.fill(2).await {
            return None;
        }
        let head = self.unread.split_to(2);
        assert_eq!(head[1] & 0x80, 0, "server frames are not masked");
        let len = match head[1] {
            126 => {
                assert!(self.fill(2).await);
                let len = self.unread.split_to(2);
                usize::from(u16::from_be_bytes([len[0], len[1]]))
            }
            127 => {
                assert!(self.fill(8).await);
                let len = self.unread.split_to(8);
                u64::from_be_bytes(len[..].try_into().unwrap()) as usize
            }
            len => usize::from(len),
        };
        assert!(self.fill(len).await, "a frame was cut");
        Some((head[0] & 0x0f, self.unread.split_to(len).to_vec()))
    }
}

/// An extended `CONNECT` for `protocol` with WebSocket version `version`.
async fn extended_connect(
    client: &Client,
    path: &str,
    protocol: &'static str,
    version: &str,
) -> (http::Response<::h2::RecvStream>, ::h2::SendStream<Bytes>) {
    let mut ready = client.clone().ready().await.unwrap();
    // The server's SETTINGS allow it.
    for _ in 0..500 {
        if ready.is_extended_connect_protocol_enabled() {
            break;
        }
        tokio::time::sleep(Duration::from_millis(10)).await;
    }
    assert!(ready.is_extended_connect_protocol_enabled());
    let request = http::Request::builder()
        .method("CONNECT")
        .uri(format!("http://localhost{path}"))
        .header("sec-websocket-version", version)
        .extension(::h2::ext::Protocol::from_static(protocol))
        .body(())
        .unwrap();
    let (answer, send) = ready.send_request(request, false).unwrap();
    (answer.await.unwrap(), send)
}

pub(super) async fn open_socket(client: &Client, path: &str) -> Socket {
    let (answer, send) = extended_connect(client, path, "websocket", "13").await;
    assert_eq!(answer.status(), 200);
    let headers = answer.headers();
    assert!(!headers.contains_key("sec-websocket-accept"));
    assert!(!headers.contains_key("content-length"));
    Socket {
        send,
        recv: answer.into_body(),
        unread: BytesMut::new(),
    }
}

#[test]
fn an_h2_websocket_echoes_next_to_other_requests() {
    let (port, log) = serve(tls_limits());
    block_on(async move {
        let mut client = connected(port).await;
        let mut socket = open_socket(&client, "/ws").await;

        socket.send(TEXT, b"hello").await;
        assert_eq!(socket.next().await, Some((TEXT, b"hello".to_vec())));
        let (status, _, body) = h2_send(&mut client, "GET", "/beside", b"").await;
        assert_eq!((status, &body[..]), (200, &b"/beside"[..]));
        socket.send(BINARY, &[1, 2]).await;
        assert_eq!(socket.next().await, Some((BINARY, vec![1, 2])));
        socket.send(PING, b"p").await;
        assert_eq!(socket.next().await, Some((PONG, b"p".to_vec())));

        socket.send(CLOSE, b"\x03\xe8bye").await;
        assert_eq!(socket.next().await, Some((CLOSE, b"\x03\xe8bye".to_vec())));
        assert_eq!(socket.next().await, None, "the stream ends");
        let closed = logged(&log, |r| r.kind() == WS_CLOSED).await;
        assert_eq!((closed.code, &closed.body[..]), (1000, &b"bye"[..]));
    });
}

#[test]
fn an_h2_websocket_carries_messages_bigger_than_the_flow_control_window() {
    let (port, _) = serve(tls_limits());
    let message: Vec<u8> = (0..3_000_000u32).map(|i| (i % 251) as u8).collect();
    block_on(async move {
        let client = connected(port).await;
        let mut socket = open_socket(&client, "/wide").await;

        socket.send(BINARY, &message).await;

        let (opcode, echoed) = socket.next().await.unwrap();
        assert_eq!(opcode, BINARY);
        assert!(echoed == message, "the message changed on the way");
    });
}

#[test]
fn dart_closes_an_h2_websocket() {
    let (port, log) = serve(tls_limits());
    block_on(async move {
        let client = connected(port).await;
        let mut socket = open_socket(&client, "/bye").await;

        assert_eq!(socket.next().await, Some((CLOSE, b"\x0f\xa0done".to_vec())));
        socket.send(CLOSE, b"\x0f\xa0").await;

        assert_eq!(socket.next().await, None);
        let closed = logged(&log, |r| r.kind() == WS_CLOSED).await;
        assert_eq!(closed.code, 4000);
    });
}

#[test]
fn a_too_big_message_closes_an_h2_websocket_with_1009() {
    let (port, log) = serve(tls_limits());
    block_on(async move {
        let client = connected(port).await;
        let mut socket = open_socket(&client, "/ws").await;

        socket.send(TEXT, b"more than eight").await;

        assert_eq!(
            socket.next().await,
            Some((CLOSE, 1009u16.to_be_bytes().to_vec()))
        );
        assert_eq!(socket.next().await, None);
        assert_eq!(logged(&log, |r| r.kind() == WS_CLOSED).await.code, 1009);
    });
}

#[test]
fn an_h2_websocket_whose_client_does_not_read_is_closed_with_1008() {
    let (port, log) = serve(tls_limits());
    block_on(async move {
        let mut client = connected(port).await;
        // 2 MB of messages against a queue of 1 MiB.
        let _socket = open_socket(&client, "/flood").await;

        assert_eq!(logged(&log, |r| r.kind() == WS_CLOSED).await.code, 1008);
        let (status, _, _) = h2_send(&mut client, "GET", "/after", b"").await;
        assert_eq!(status, 200);
    });
}

#[test]
fn a_reset_h2_websocket_is_reported_as_abnormal() {
    let (port, log) = serve(tls_limits());
    block_on(async move {
        let client = connected(port).await;
        let mut socket = open_socket(&client, "/ws").await;

        socket.send.send_reset(::h2::Reason::CANCEL);

        assert_eq!(logged(&log, |r| r.kind() == WS_CLOSED).await.code, 1006);
    });
}

#[test]
fn an_h2_websocket_is_reported_closed_when_the_connection_ends() {
    let (port, log) = serve(tls_limits());
    block_on(async move {
        let client = connected(port).await;
        let _socket = open_socket(&client, "/ws").await;
    });

    assert_eq!(wait_for(&log, |r| r.kind() == WS_CLOSED).code, 1006);
}

#[test]
fn dart_may_refuse_an_h2_websocket_with_a_plain_answer() {
    let (port, _) = serve(tls_limits());
    block_on(async move {
        let mut client = connected(port).await;

        let (answer, _send) = extended_connect(&client, "/plain", "websocket", "13").await;

        assert_eq!(answer.headers()["content-length"], "6");
        let (status, _, _) = h2_send(&mut client, "GET", "/after", b"").await;
        assert_eq!(status, 200);
    });
}

#[test]
fn an_extended_connect_for_something_else_is_refused() {
    let (port, _) = serve(tls_limits());
    block_on(async move {
        let client = connected(port).await;

        let (other, _send) = extended_connect(&client, "/ws", "connect-udp", "13").await;
        assert_eq!(other.status(), 501);

        let (old, _send) = extended_connect(&client, "/ws", "websocket", "8").await;
        assert_eq!(old.status(), 400);
        assert_eq!(old.headers()["sec-websocket-version"], "13");
    });
}

/// Runs the app on this thread until `done`, while `client` runs on another.
pub(super) fn run_beside(
    core: &mut EventLoop,
    client: impl FnOnce() + Send + 'static,
    mut each_turn: impl FnMut(&mut EventLoop, &[Rec], &mut Vec<u8>),
) {
    let client = std::thread::spawn(client);
    let mut inb = vec![0u8; 1 << 18];
    let mut out = Vec::new();
    let end = Instant::now() + Duration::from_secs(10);
    while !client.is_finished() {
        assert!(Instant::now() < end, "the client did not finish");
        let records = turn(core, &mut inb, &mut out, 1000);
        each_turn(core, &records, &mut out);
    }
    client.join().unwrap();
}

#[test]
fn an_h2_websocket_that_leaves_a_ping_unanswered_is_closed() {
    let (mut core, port) = new_core(tls_limits());
    let mut closed = None;
    run_beside(
        &mut core,
        move || {
            block_on(async move {
                let client = connected(port).await;
                let mut socket = open_socket(&client, "/ws").await;
                assert_eq!(socket.next().await, Some((PING, Vec::new())));
                socket.send(PONG, b"").await;
                assert_eq!(socket.next().await, Some((PING, Vec::new())));
                assert_eq!(
                    socket.next().await,
                    Some((CLOSE, 1001u16.to_be_bytes().to_vec()))
                );
                assert_eq!(socket.next().await, None);
            });
        },
        |_, records, out| {
            for record in records {
                if record.kind() == 0 {
                    respond_with(out, record.id, 0, 9, b"", &50u64.to_le_bytes());
                } else if record.kind() == WS_CLOSED {
                    closed = Some(record.code);
                }
            }
        },
    );
    assert_eq!(closed, Some(1006));
}

#[test]
fn an_open_h2_websocket_does_not_hold_up_a_drain() {
    let (mut core, port) = new_core(tls_limits());
    let mut drained = false;
    run_beside(
        &mut core,
        move || {
            block_on(async move {
                let client = connected(port).await;
                let mut socket = open_socket(&client, "/ws").await;
                socket.send(TEXT, b"drain").await;
                assert_eq!(socket.next().await, Some((TEXT, b"drain".to_vec())));
                tokio::time::sleep(Duration::from_millis(200)).await;
                // It still belongs to the app.
                socket.send(TEXT, b"after").await;
                assert_eq!(socket.next().await, Some((TEXT, b"after".to_vec())));
            });
        },
        |core, records, _| {
            if records.iter().any(|r| r.kind() == WS_TEXT) && !core.draining {
                core.start_drain();
            }
            drained |= core.take_drained();
        },
    );
    assert!(drained);
}

#[test]
fn an_h2_websocket_waits_while_dart_is_behind() {
    let (mut core, port) = new_core(tls_limits());
    let mut held = 0;
    run_beside(
        &mut core,
        move || {
            block_on(async move {
                let client = connected(port).await;
                let mut socket = open_socket(&client, "/ws").await;
                socket.send(TEXT, b"one").await;
                assert_eq!(socket.next().await, Some((TEXT, b"one".to_vec())));
            });
        },
        |core, records, out| {
            if records.iter().any(|r| r.kind() == 0) {
                core.outbox.force_unacked(WS_UNACKED + 1);
            } else if core.outbox.unacked_websocket_bytes() > WS_UNACKED {
                assert!(records.iter().all(|r| r.kind() != WS_TEXT));
                held += 1;
                if held == 100 {
                    respond_with(out, (WS_UNACKED + 1) as u64, 0, 5, b"", b"");
                }
            }
        },
    );
    assert!(held >= 100);
}
