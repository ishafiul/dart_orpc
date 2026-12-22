//! What Dart sends back: raw response records, well formed or not, for
//! live and unknown requests, streams and WebSockets. Dart is trusted, but
//! a bug there must not take the process down with it.
//!
//! Input: raw answer records, then 0xFF 0xFF and the script for the app,
//! which answers a fixed set of pipelined requests.
#![no_main]

#[path = "../common/mod.rs"]
mod common;

use libfuzzer_sys::fuzz_target;
use rust_http::protocol::response_record::ResponseRecords;

const REQUESTS: &[u8] = b"GET /a HTTP/1.1\r\nHost: a\r\n\r\n\
POST /b HTTP/1.1\r\nHost: a\r\nContent-Length: 3\r\n\r\nabc\
GET /c HTTP/1.1\r\nHost: a\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n\
Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\nSec-WebSocket-Version: 13\r\n\r\n";

fuzz_target!(|data: &[u8]| {
    let at = data
        .windows(2)
        .position(|w| w == [0xFF, 0xFF])
        .unwrap_or(data.len());
    let raw = &data[..at];
    let script = data.get(at + 2..).unwrap_or_default();
    // The parser alone: every record it yields lies inside the input.
    for record in ResponseRecords::new(raw) {
        assert!(record.lines.len() + record.body.len() <= raw.len());
        let _ = (
            record.gzip(),
            record.says_close(),
            record.body_word(0),
            record.body_word(1),
        );
    }
    let mut script = common::Script::new(script);
    common::with_harness(common::small_limits(false), |harness| {
        harness.session(&[REQUESTS.to_vec()], &mut script, raw);
    });
});
