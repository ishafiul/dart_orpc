//! Dart holds a request body or a WebSocket whose listener is behind: the
//! client has to wait, and nothing is lost.

use super::h2_streams::{TEXT, connected, open_socket, run_beside};
use super::*;

const REQUEST_BODY: u32 = InboundKind::RequestBody as u32;
const REQUEST_BODY_END: u32 = InboundKind::RequestBodyEnd as u32;
const PING_INTERVAL: u16 = 9;
const WS_HOLD_KIND: u16 = 10;
const BODY_HOLD_KIND: u16 = 11;

fn streaming(body: usize) -> Limits {
    Limits {
        body,
        multipart: body,
        stream_request_bodies: true,
        body_timeout: Duration::from_millis(200),
        ..limits()
    }
}

fn hold(core: &mut EventLoop, inb: &mut [u8], id: u64, kind: u16, held: bool) -> Vec<Rec> {
    let mut out = Vec::new();
    respond_with(&mut out, id, u16::from(held), kind, b"", b"");
    let n = core.run_us(&out, inb, 0).unwrap();
    records(&inb[..n])
}

fn body_of(records: &[Rec]) -> Vec<u8> {
    let chunks = records.iter().filter(|r| r.kind() == REQUEST_BODY);
    chunks.flat_map(|r| r.body.clone()).collect()
}

/// A streamed body of which `first` arrived and that is held now.
fn held_body(lim: Limits, length: usize) -> (EventLoop, Vec<u8>, StdStream, u64) {
    let (mut core, port) = new_core(lim);
    let mut inb = vec![0u8; 1 << 18];
    let mut s = connect(port);
    write!(
        s,
        "POST /up HTTP/1.1\r\nHost: a\r\nContent-Length: {length}\r\n\r\nab"
    )
    .unwrap();
    let got = collect(&mut core, &mut inb, 2);
    let id = got[0].id;
    assert_eq!(body_of(&got), b"ab");
    assert!(hold(&mut core, &mut inb, id, BODY_HOLD_KIND, true).is_empty());
    (core, inb, s, id)
}

#[test]
fn a_held_body_is_not_read_until_dart_catches_up() {
    let (mut core, mut inb, mut s, id) = held_body(streaming(10), 5);
    s.write_all(b"cde").unwrap();

    // Longer than the body timeout: the client is not the slow one.
    let held = records_for(&mut core, &mut inb, Duration::from_millis(400));
    assert!(held.is_empty(), "{held:?}");

    let mut got = hold(&mut core, &mut inb, id, BODY_HOLD_KIND, false);
    got.extend(collect(&mut core, &mut inb, 2 - got.len()));
    assert_eq!(body_of(&got), b"cde");
    assert_eq!((got[1].kind(), got[1].code), (REQUEST_BODY_END, 0));
}

#[test]
fn the_body_timeout_starts_again_after_a_hold() {
    let (mut core, mut inb, _s, id) = held_body(streaming(10), 5);
    assert!(records_for(&mut core, &mut inb, Duration::from_millis(300)).is_empty());

    hold(&mut core, &mut inb, id, BODY_HOLD_KIND, false);

    assert!(records_for(&mut core, &mut inb, Duration::from_millis(100)).is_empty());
    let got = records_for(&mut core, &mut inb, Duration::from_millis(400));
    assert_eq!((got[0].kind(), got[0].code), (REQUEST_BODY_END, 408));
}

#[test]
fn a_client_that_leaves_a_held_body_is_reported() {
    let (mut core, mut inb, s, id) = held_body(streaming(10), 5);
    drop(s);

    let gone = records_for(&mut core, &mut inb, Duration::from_millis(100));
    assert_eq!(gone.len(), 1);
    assert_eq!((gone[0].id, gone[0].kind()), (id, REQUEST_GONE));
    let mut got = hold(&mut core, &mut inb, id, BODY_HOLD_KIND, false);
    got.extend(collect(&mut core, &mut inb, 1 - got.len()));
    assert_eq!((got[0].kind(), got[0].code), (REQUEST_BODY_END, 400));
}

#[test]
fn a_connection_serves_on_after_a_held_body() {
    let (mut core, mut inb, mut s, id) = held_body(streaming(10), 5);
    s.write_all(b"cdeGET /next HTTP/1.1\r\nHost: a\r\n\r\n")
        .unwrap();
    // The answer does not end the hold: Dart may still read the body.
    let mut out = Vec::new();
    respond_with(&mut out, id, 200, 0, b"", b"ok");
    core.run_us(&out, &mut inb, 0).unwrap();
    assert!(records_for(&mut core, &mut inb, Duration::from_millis(50)).is_empty());

    let mut got = hold(&mut core, &mut inb, id, BODY_HOLD_KIND, false);
    got.extend(collect(&mut core, &mut inb, 3 - got.len()));
    assert!(got.iter().any(|r| r.target == "/next"), "{got:?}");
}

#[test]
fn a_held_websocket_is_not_read_until_dart_catches_up() {
    let (mut core, port) = new_core(limits());
    let mut inb = vec![0u8; 1 << 18];
    let (id, tx) = ws_on(&mut core, &mut inb, port, "/ws");
    hold(&mut core, &mut inb, id, WS_HOLD_KIND, true);
    for _ in 0..3 {
        tx.send(Message::text("hi")).unwrap();
    }
    assert!(records_for(&mut core, &mut inb, Duration::from_millis(100)).is_empty());

    let mut got = hold(&mut core, &mut inb, id, WS_HOLD_KIND, false);
    got.extend(collect(&mut core, &mut inb, 3 - got.len()));
    assert_eq!(got.len(), 3);
    assert!(got.iter().all(|r| r.kind() == WS_TEXT && r.body == b"hi"));
}

#[test]
fn a_held_websocket_can_close_without_giving_dart_more() {
    let (mut core, port) = new_core(limits());
    let mut inb = vec![0u8; 1 << 18];
    let client = std::thread::spawn(move || {
        let mut ws = ws_client(port, "/ws");
        for _ in 0..3 {
            ws.send(Message::text("hi")).unwrap();
        }
        while ws.read().is_ok() {}
    });
    let request = collect(&mut core, &mut inb, 1).pop().unwrap();
    let mut out = Vec::new();
    app(&request, &mut out);
    respond_with(&mut out, request.id, 1, WS_HOLD_KIND, b"", b"");
    core.run_us(&out, &mut inb, 0).unwrap();
    assert!(records_for(&mut core, &mut inb, Duration::from_millis(100)).is_empty());

    let mut out = Vec::new();
    respond_with(&mut out, request.id, 4000, 4, b"", b"done");
    let n = core.run_us(&out, &mut inb, 0).unwrap();
    let mut got = records(&inb[..n]);
    got.extend(collect(&mut core, &mut inb, 1 - got.len()));

    assert_eq!((got[0].kind(), got[0].code), (WS_CLOSED, 4000));
    client.join().unwrap();
}

#[test]
fn a_held_websocket_is_not_closed_for_a_missing_pong() {
    let (mut core, port) = new_core(limits());
    let mut inb = vec![0u8; 1 << 18];
    // This client never reads, so it never answers a ping.
    let (id, _tx) = ws_on(&mut core, &mut inb, port, "/ws");
    hold(&mut core, &mut inb, id, WS_HOLD_KIND, true);
    let mut out = Vec::new();
    respond_with(&mut out, id, 0, PING_INTERVAL, b"", &50u64.to_le_bytes());
    core.run_us(&out, &mut inb, 0).unwrap();
    assert!(records_for(&mut core, &mut inb, Duration::from_millis(300)).is_empty());
    assert_eq!(core.websockets.len(), 1);

    // Once Dart reads again, a missing pong counts.
    hold(&mut core, &mut inb, id, WS_HOLD_KIND, false);
    let end = Instant::now() + Duration::from_secs(5);
    while core.connections.iter().any(|(_, c)| !c.shut) {
        assert!(Instant::now() < end, "still open");
        let later = core.now + Duration::from_millis(60);
        core.now = later;
        core.run_timers();
        core.fill(&mut inb).unwrap();
    }
}

#[test]
fn a_held_h2_body_stops_the_client_and_arrives_whole() {
    const SIZE: usize = 2 << 20;
    let (mut core, port) = new_core(streaming(SIZE));
    let body: Vec<u8> = (0..SIZE).map(|i| (i % 251) as u8).collect();
    let sent = body.clone();
    let mut got = Vec::new();
    let mut id = 0;
    let mut turns = 0;
    let mut ended = None;
    run_beside(
        &mut core,
        move || {
            block_on(async move {
                let client = connected(port).await;
                let (answer, mut send) = h2_start_body(&client, "/never", &sent).await;
                send.send_data(Bytes::new(), true).unwrap();
                assert_eq!(answer.await.unwrap().status(), 200);
            });
        },
        |_, records, out| {
            got.extend(body_of(records));
            for r in records {
                match r.kind() {
                    0 => {
                        id = r.id;
                        respond_with(out, id, 1, BODY_HOLD_KIND, b"", b"");
                    }
                    REQUEST_BODY_END => {
                        ended = Some(r.code);
                        respond_with(out, id, 200, 0, b"", b"");
                    }
                    _ => {}
                }
            }
            if id == 0 {
                return;
            }
            turns += 1;
            // Longer than the body timeout.
            if turns == 300 {
                assert!(got.len() < SIZE / 2, "{} bytes came", got.len());
                respond_with(out, id, 0, BODY_HOLD_KIND, b"", b"");
            }
        },
    );
    assert_eq!(ended, Some(0));
    assert!(got == body, "the body changed on the way");
}

#[test]
fn a_held_h2_websocket_waits_until_dart_catches_up() {
    let (mut core, port) = new_core(tls_limits());
    let mut id = 0;
    let mut turns = 0;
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
        |_, records, out| {
            if let Some(request) = records.iter().find(|r| r.kind() == 0) {
                id = request.id;
                respond_with(out, id, 1, WS_HOLD_KIND, b"", b"");
            } else if id != 0 && turns < 100 {
                assert!(records.iter().all(|r| r.kind() != WS_TEXT));
                turns += 1;
                if turns == 100 {
                    respond_with(out, id, 0, WS_HOLD_KIND, b"", b"");
                }
            }
        },
    );
    assert!(turns >= 100);
}
