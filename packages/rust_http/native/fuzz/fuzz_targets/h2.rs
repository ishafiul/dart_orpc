//! HTTP/2 frames after the prior-knowledge preface: the glue between the
//! h2 crate, the loop and Dart's answers (streams, bodies, flow control,
//! resets, streamed bodies both ways, WebSockets). No input may panic.
//!
//! Input: frame bytes (writes cut at 0xFE), then 0xFF 0xFF and the script.
#![no_main]

#[path = "../common/mod.rs"]
mod common;

use libfuzzer_sys::fuzz_target;

const PREFACE: &[u8] = b"PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n";

fuzz_target!(|data: &[u8]| {
    let (frames, script) = common::split(data, &[0xFF, 0xFF]);
    let mut writes = vec![PREFACE.to_vec()];
    writes.extend(frames);
    let mut script = common::Script::new(&script);
    // Both ways to hand over request bodies.
    let streaming = data.len() % 2 == 1;
    common::with_harness(common::small_limits(streaming), |harness| {
        harness.session(&writes, &mut script, b"");
    });
});
