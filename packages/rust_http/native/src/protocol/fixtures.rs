//! Golden fixtures shared with the Dart tests, so the two sides of the
//! record layout cannot drift apart silently.
//!
//! Files live in `test/fixtures/protocol/` of the package:
//! - `inbound.bin`: records from Rust, made here by the real encoders.
//!   `test/unit/protocol/fixtures_test.dart` decodes them.
//! - `outbound.bin`: records from Dart, made by `OutboundRecordWriter` in
//!   that Dart test. The test here decodes them.
//! - `constants.txt`: flags, kinds and sizes, made here. The Dart test
//!   compares its own constants with it.
//!
//! A file this side makes is compared byte for byte. After an intended
//! layout change, rewrite it with
//! `RUST_HTTP_UPDATE_FIXTURES=1 cargo test fixtures`, bump
//! [`crate::ABI_VERSION`], and make the Dart test pass again.

use std::fmt::Write as _;
use std::path::PathBuf;
use std::time::Instant;

use crate::http::head::{HeadParse, parse_request};
use crate::limits::Limits;
use crate::native_memory::{EXTERNAL_BODY_LEN, ExternalBody};
use crate::protocol::kinds::{InboundKind, OutboundKind, answer_flags, request_flags};
use crate::protocol::outbox::Outbox;
use crate::protocol::read_u64;
use crate::protocol::request_record::{HEAD_LEN, Peer, RecordHead};
use crate::protocol::response_record::{self, ResponseRecords};

/// The fake address and token an external body has in `inbound.bin`.
const FIXED_ADDRESS: u64 = 0x1111_2222_3333_4444;
const FIXED_TOKEN: u64 = 0x5555_6666_7777_8888;

/// Bytes of the external bodies in `inbound.bin`: big enough to move for
/// any threshold up to the WebSocket one.
const BIG: usize = 64 * 1024;

fn dir() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../test/fixtures/protocol")
}

/// Compares `bytes` with fixture `name`, or rewrites the fixture.
fn golden(name: &str, bytes: &[u8]) {
    let path = dir().join(name);
    if std::env::var_os("RUST_HTTP_UPDATE_FIXTURES").is_some() {
        std::fs::create_dir_all(dir()).expect("fixture dir");
        std::fs::write(&path, bytes).expect("write fixture");
        return;
    }
    let expected = std::fs::read(&path).unwrap_or_default();
    assert!(
        expected == bytes,
        "{} differs from what Rust writes now. If the layout change is \
         intended, run `RUST_HTTP_UPDATE_FIXTURES=1 cargo test fixtures`, bump \
         ABI_VERSION and update the Dart side.",
        path.display()
    );
}

fn peer(ip: [u8; 16], port: u16) -> Peer {
    let mut peer = [0; 18];
    peer[..16].copy_from_slice(&ip);
    peer[16..].copy_from_slice(&port.to_le_bytes());
    peer
}

const LOCALHOST_V4: [u8; 16] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0xff, 0xff, 127, 0, 0, 1];
const LOCALHOST_V6: [u8; 16] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1];

/// Parses `request` into a record appended to `out`.
fn parse(out: &mut Vec<u8>, request: &[u8], id: u64, peer: &Peer, limits: &Limits) {
    let at = out.len();
    out.resize(at + BIG + 4096, 0);
    let head = match parse_request(request, id, peer, out, at, limits, Instant::now()) {
        HeadParse::Complete { .. } | HeadParse::BodyFollows { .. } => RecordHead::read(&out[at..]),
        _ => panic!("fixture request did not parse"),
    };
    out.truncate(at + head.body_offset() + head.body_len as usize);
}

/// Swaps the live external body references in `batch` for fixed values,
/// after checking their length and freeing them.
fn pin_external_bodies(batch: &mut [u8]) {
    let mut at = 0;
    while at + HEAD_LEN <= batch.len() {
        let head = RecordHead::read(&batch[at..]);
        if head.has_external_body() {
            let reference = at + head.body_offset();
            assert_eq!(head.body_len as usize, EXTERNAL_BODY_LEN);
            assert_eq!(read_u64(batch, reference + 16), BIG as u64);
            // SAFETY: the encoder just leaked it and Dart never saw it.
            let bytes = unsafe { ExternalBody::take(&batch[reference..reference + 24]) };
            assert_eq!(bytes.len(), BIG);
            batch[reference..reference + 8].copy_from_slice(&FIXED_ADDRESS.to_le_bytes());
            batch[reference + 8..reference + 16].copy_from_slice(&FIXED_TOKEN.to_le_bytes());
        }
        at += head.record_len();
    }
}

#[test]
fn inbound_records_match_the_fixture() {
    let limits = Limits::from_dart(1 << 20, 1 << 20, 10_000, 0, 0, 10_000);
    let streaming = Limits {
        stream_request_bodies: true,
        ..limits
    };
    let v4 = peer(LOCALHOST_V4, 8080);
    let v6 = peer(LOCALHOST_V6, 443);
    let mut batch = Vec::new();

    // 1. A whole request: known and unknown headers, a small body.
    parse(
        &mut batch,
        b"POST /a?b=1 HTTP/1.0\r\nUser-Agent: ua\r\nX-Test: Yes\r\n\
          Content-Length: 2\r\n\r\nhi",
        7,
        &v4,
        &limits,
    );
    // 2. A whole request with a big body, moved to Dart.
    let mut put = b"PUT /upload HTTP/1.1\r\nHost: x\r\nContent-Length: 65536\r\n\r\n".to_vec();
    put.resize(put.len() + BIG, b'z');
    parse(&mut batch, &put, 8, &v4, &limits);
    // 3. A WebSocket upgrade from IPv6, with a non-ASCII target.
    parse(
        &mut batch,
        b"GET /ws/\xc3\xa9 HTTP/1.1\r\nHost: x\r\nConnection: Upgrade\r\n\
          Upgrade: websocket\r\nSec-WebSocket-Version: 13\r\n\
          Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\n\r\n",
        9,
        &v6,
        &limits,
    );
    // 4. The head of a streamed body.
    parse(
        &mut batch,
        b"POST /stream HTTP/1.1\r\nHost: x\r\nTransfer-Encoding: chunked\r\n\r\n",
        11,
        &v4,
        &streaming,
    );

    // 5. Records that are not requests.
    let mut outbox = Outbox::default();
    outbox.push_body_chunk(11, b"abc".to_vec());
    outbox.push_body_chunk(11, vec![b'q'; BIG]);
    outbox.push(11, InboundKind::RequestBodyEnd, 413, b"");
    outbox.push(9, InboundKind::WebSocketText, 0, b"hi");
    outbox.push(9, InboundKind::WebSocketBinary, 0, &[1, 2, 3]);
    outbox.push(9, InboundKind::WebSocketClosed, 1001, b"bye");
    outbox.push(12, InboundKind::StreamSent, 0, &99u64.to_le_bytes());
    outbox.push(12, InboundKind::StreamGone, 0, b"");
    outbox.push(13, InboundKind::RequestGone, 0, b"");
    let at = batch.len();
    batch.resize(at + 4096, 0);
    let moved = outbox.drain_into(&mut batch[at..]);
    batch.truncate(at + moved);
    assert!(outbox.is_empty());

    pin_external_bodies(&mut batch);
    golden("inbound.bin", &batch);
}

#[test]
fn outbound_records_from_dart_decode() {
    let bytes = std::fs::read(dir().join("outbound.bin")).expect(
        "outbound.bin is missing: run `dart test test/unit/protocol/fixtures_test.dart` \
         with RUST_HTTP_UPDATE_FIXTURES=1",
    );
    let records: Vec<_> = ResponseRecords::new(&bytes).collect();
    let summary: Vec<_> = records
        .iter()
        .map(|r| (r.id, r.status, r.kind, r.flags, r.lines, r.body))
        .collect();
    let mut start_body = 5u64.to_le_bytes().to_vec();
    start_body.extend_from_slice(b"first");
    let mut accept_body = 9u64.to_le_bytes().to_vec();
    accept_body.extend_from_slice(&(1u64 << 20).to_le_bytes());
    let ping = 30_000u64.to_le_bytes();
    let gzip_close = answer_flags::GZIP | answer_flags::CONNECTION_CLOSE;
    assert_eq!(
        summary,
        vec![
            (
                1,
                200,
                OutboundKind::Answer,
                gzip_close,
                &b"content-type: text/plain\r\nx-a: b\r\n"[..],
                &b"ok"[..],
            ),
            (
                2,
                200,
                OutboundKind::StreamStart,
                0,
                &b""[..],
                &start_body[..]
            ),
            (5, 0, OutboundKind::StreamPart, 0, &b""[..], &b"more"[..]),
            (5, 1, OutboundKind::StreamEnd, 0, &b""[..], &b""[..]),
            (
                3,
                101,
                OutboundKind::WebSocketAccept,
                0,
                &b""[..],
                &accept_body[..]
            ),
            (9, 0, OutboundKind::WebSocketText, 0, &b""[..], &b"hi"[..]),
            (
                9,
                0,
                OutboundKind::WebSocketBinary,
                0,
                &b""[..],
                &[1, 2, 3][..]
            ),
            (
                9,
                1000,
                OutboundKind::WebSocketClose,
                0,
                &b""[..],
                &b"bye"[..]
            ),
            (123, 0, OutboundKind::WebSocketAck, 0, &b""[..], &b""[..]),
            (
                9,
                0,
                OutboundKind::WebSocketPingInterval,
                0,
                &b""[..],
                &ping[..]
            ),
            (9, 1, OutboundKind::WebSocketHold, 0, &b""[..], &b""[..]),
            (7, 0, OutboundKind::RequestBodyHold, 0, &b""[..], &b""[..]),
        ]
    );
    assert!(records[0].gzip() && records[0].says_close());

    // The Rust test encoder writes what Dart writes.
    let mut first = Vec::new();
    response_record::encode(
        &mut first,
        1,
        200,
        gzip_close,
        b"content-type: text/plain\r\nx-a: b\r\n",
        b"ok",
    );
    assert_eq!(&bytes[..first.len()], &first[..]);
}

/// Every inbound kind, by its Dart name. The match makes a new kind fail
/// to compile until it is listed.
fn inbound_name(kind: InboundKind) -> &'static str {
    match kind {
        InboundKind::Request => "request",
        InboundKind::WebSocketText => "webSocketText",
        InboundKind::WebSocketBinary => "webSocketBinary",
        InboundKind::WebSocketClosed => "webSocketClosed",
        InboundKind::StreamSent => "streamSent",
        InboundKind::StreamGone => "streamGone",
        InboundKind::RequestBody => "requestBody",
        InboundKind::RequestBodyEnd => "requestBodyEnd",
        InboundKind::RequestGone => "requestGone",
        InboundKind::WebSocketSent => "webSocketSent",
    }
}

const INBOUND_KINDS: [InboundKind; 10] = [
    InboundKind::Request,
    InboundKind::WebSocketText,
    InboundKind::WebSocketBinary,
    InboundKind::WebSocketClosed,
    InboundKind::StreamSent,
    InboundKind::StreamGone,
    InboundKind::RequestBody,
    InboundKind::RequestBodyEnd,
    InboundKind::RequestGone,
    InboundKind::WebSocketSent,
];

/// Every outbound kind, by its Dart name; see [`inbound_name`].
fn outbound_name(kind: OutboundKind) -> &'static str {
    match kind {
        OutboundKind::Answer => "answer",
        OutboundKind::WebSocketAccept => "webSocketAccept",
        OutboundKind::WebSocketText => "webSocketText",
        OutboundKind::WebSocketBinary => "webSocketBinary",
        OutboundKind::WebSocketClose => "webSocketClose",
        OutboundKind::WebSocketAck => "webSocketAck",
        OutboundKind::StreamStart => "streamStart",
        OutboundKind::StreamPart => "streamPart",
        OutboundKind::StreamEnd => "streamEnd",
        OutboundKind::WebSocketPingInterval => "webSocketPingInterval",
        OutboundKind::WebSocketHold => "webSocketHold",
        OutboundKind::RequestBodyHold => "requestBodyHold",
    }
}

#[test]
fn constants_match_the_fixture() {
    let mut text = String::new();
    let mut line = |name: &str, value: u64| {
        let _ = writeln!(text, "{name}={value}");
    };
    line("abi_version", u64::from(crate::ABI_VERSION.unsigned_abs()));
    line("inbound_head_len", HEAD_LEN as u64);
    line("outbound_head_len", response_record::HEAD_LEN as u64);
    line("external_body_len", EXTERNAL_BODY_LEN as u64);
    line("request_flags.http10", request_flags::HTTP10.into());
    line(
        "request_flags.webSocketUpgrade",
        request_flags::WEBSOCKET_UPGRADE.into(),
    );
    line(
        "request_flags.externalBody",
        request_flags::EXTERNAL_BODY.into(),
    );
    line(
        "request_flags.streamingBody",
        request_flags::STREAMING_BODY.into(),
    );
    line("request_flags.http2", request_flags::HTTP2.into());
    line("request_flags.kindShift", request_flags::KIND_SHIFT.into());
    for kind in INBOUND_KINDS {
        line(&format!("inbound_kind.{}", inbound_name(kind)), kind as u64);
    }
    for wire in 0..=u16::from(u8::MAX) {
        if let Some(kind) = OutboundKind::from_wire(wire) {
            line(
                &format!("outbound_kind.{}", outbound_name(kind)),
                wire.into(),
            );
        }
    }
    line("ws_sent_report", crate::limits::WS_SENT_REPORT as u64);
    line("answer_flags.gzip", answer_flags::GZIP.into());
    line(
        "answer_flags.connectionClose",
        answer_flags::CONNECTION_CLOSE.into(),
    );
    line(
        "header_names.known",
        crate::protocol::header_names::KNOWN.into(),
    );
    golden("constants.txt", text.as_bytes());
}
