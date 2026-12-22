//! WebSocket frames from a client after an accepted upgrade: fragments,
//! control frames, masks, sizes over the limit, closes, with the app
//! echoing, sending and closing. No input may panic.
//!
//! Input: client frame bytes (writes cut at 0xFE), then 0xFF 0xFF and the
//! script for the app after the upgrade.
#![no_main]

#[path = "../common/mod.rs"]
mod common;

use libfuzzer_sys::fuzz_target;

const UPGRADE: &[u8] =
    b"GET /ws HTTP/1.1\r\nHost: a\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n\
Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\nSec-WebSocket-Version: 13\r\n\r\n";

fuzz_target!(|data: &[u8]| {
    let (frames, script) = common::split(data, &[0xFF, 0xFF]);
    let mut writes = vec![UPGRADE.to_vec()];
    writes.extend(frames);
    // The app first accepts the upgrade (no extra lines, mode 3, a max
    // message of 16 * script byte + 1, then maybe a ping interval).
    let script = [&[0u8, 3][..], &script].concat();
    let mut script = common::Script::new(&script);
    common::with_harness(common::small_limits(false), |harness| {
        harness.session(&writes, &mut script, b"");
    });
});
