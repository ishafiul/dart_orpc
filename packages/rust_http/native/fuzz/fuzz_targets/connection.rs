//! The HTTP/1.1 connection state machine over a real socket: pipelined
//! requests, bodies (whole and streamed to Dart), upgrades, and answers
//! of every kind. No input may panic, and no connection may outlive its
//! client.
//!
//! Input: a flags byte, client bytes (writes cut at 0xFE), then 0xFF 0xFF
//! and the script that steers the app's answers.
#![no_main]

#[path = "../common/mod.rs"]
mod common;

use libfuzzer_sys::fuzz_target;

fuzz_target!(|data: &[u8]| {
    let Some((&flags, rest)) = data.split_first() else {
        return;
    };
    let (writes, script) = common::split(rest, &[0xFF, 0xFF]);
    let mut script = common::Script::new(&script);
    common::with_harness(common::small_limits(flags & 1 != 0), |harness| {
        harness.session(&writes, &mut script, b"");
    });
});
