//! Messages for Dart that are not requests: WebSocket messages and stream
//! progress. They are queued as request records and copied to Dart at the
//! end of the next `rust_http_run` call.

use crate::limits::{BODY_EXTERNAL_MIN, EXTERNAL_MIN};
use crate::native_memory::ExternalBody;

use super::kinds::{InboundKind, request_flags};
use super::request_record::{HEAD_LEN, RecordHead, finish_with_body, free_external_body};

/// Queued records for Dart.
#[derive(Default)]
pub struct Outbox {
    bytes: Vec<u8>,
    /// Client WebSocket bytes given to Dart and not acknowledged yet.
    unacked_websocket_bytes: usize,
}

impl Outbox {
    /// Queues a record of `kind` for `id`. `code` goes in the port field.
    pub fn push(&mut self, id: u64, kind: InboundKind, code: u16, data: &[u8]) {
        if matches!(
            kind,
            InboundKind::WebSocketText | InboundKind::WebSocketBinary
        ) {
            self.unacked_websocket_bytes += data.len();
        }
        if data.len() >= EXTERNAL_MIN {
            let reference = ExternalBody::leak(data.to_vec());
            self.push_raw(
                id,
                kind.flags() | request_flags::EXTERNAL_BODY,
                code,
                &reference,
            );
        } else {
            self.push_raw(id, kind.flags(), code, data);
        }
    }

    /// Queues a chunk of a streamed request body. A big chunk moves to
    /// Dart as it is, without a copy.
    pub fn push_body_chunk(&mut self, id: u64, chunk: Vec<u8>) {
        let flags = InboundKind::RequestBody.flags();
        if chunk.len() >= BODY_EXTERNAL_MIN {
            let reference = ExternalBody::leak(chunk);
            self.push_raw(id, flags | request_flags::EXTERNAL_BODY, 0, &reference);
        } else {
            self.push_raw(id, flags, 0, &chunk);
        }
    }

    fn push_raw(&mut self, id: u64, flags: u32, code: u16, body: &[u8]) {
        let head = RecordHead {
            id,
            flags,
            body_len: u32::try_from(body.len()).unwrap_or(u32::MAX),
            port: code,
            ..RecordHead::default()
        };
        let at = self.bytes.len();
        self.bytes.resize(at + HEAD_LEN, 0);
        head.write(&mut self.bytes[at..]);
        self.bytes.extend_from_slice(body);
    }

    /// Queues a request record whose head and names are `head_and_names`,
    /// with `id` and `body`; a big body moves to Dart without a copy.
    pub fn push_record(&mut self, head_and_names: &[u8], id: u64, body: Vec<u8>) {
        let body_len = if body.len() >= BODY_EXTERNAL_MIN {
            crate::native_memory::EXTERNAL_BODY_LEN
        } else {
            body.len()
        };
        let at = self.bytes.len();
        self.bytes.resize(at + head_and_names.len() + body_len, 0);
        let written = finish_with_body(
            head_and_names,
            id,
            body,
            BODY_EXTERNAL_MIN,
            &mut self.bytes[at..],
        );
        debug_assert!(written.is_ok(), "sized above");
    }

    /// Whether nothing is queued.
    #[must_use]
    pub fn is_empty(&self) -> bool {
        self.bytes.is_empty()
    }

    /// Client WebSocket bytes Dart has not acknowledged.
    #[must_use]
    pub fn unacked_websocket_bytes(&self) -> usize {
        self.unacked_websocket_bytes
    }

    /// Sets the unacknowledged byte count. For tests.
    #[cfg(test)]
    pub fn force_unacked(&mut self, bytes: usize) {
        self.unacked_websocket_bytes = bytes;
    }

    /// Dart handled `bytes` of client messages.
    pub fn acknowledge(&mut self, bytes: usize) {
        self.unacked_websocket_bytes = self.unacked_websocket_bytes.saturating_sub(bytes);
    }

    /// Length of the first queued record, if any.
    #[must_use]
    pub fn first_len(&self) -> Option<usize> {
        (self.bytes.len() >= HEAD_LEN).then(|| RecordHead::read(&self.bytes).record_len())
    }

    /// Moves the whole records that fit into `out`. Returns the bytes moved.
    pub fn drain_into(&mut self, out: &mut [u8]) -> usize {
        let mut take = 0;
        while take + HEAD_LEN <= self.bytes.len() {
            let len = RecordHead::read(&self.bytes[take..]).record_len();
            if take + len > out.len() {
                break;
            }
            take += len;
        }
        out[..take].copy_from_slice(&self.bytes[..take]);
        self.bytes.drain(..take);
        take
    }
}

impl Drop for Outbox {
    fn drop(&mut self) {
        let mut at = 0;
        while at + HEAD_LEN <= self.bytes.len() {
            free_external_body(&self.bytes[at..]);
            at += RecordHead::read(&self.bytes[at..]).record_len();
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn counts_unacknowledged_message_bytes_only() {
        let mut outbox = Outbox::default();
        outbox.push(1, InboundKind::WebSocketText, 0, b"abc");
        outbox.push(1, InboundKind::WebSocketClosed, 1000, b"bye");
        assert_eq!(outbox.unacked_websocket_bytes(), 3);
        outbox.acknowledge(10);
        assert_eq!(outbox.unacked_websocket_bytes(), 0);
    }

    #[test]
    fn drains_only_whole_records() {
        let mut outbox = Outbox::default();
        outbox.push(1, InboundKind::StreamGone, 0, b"");
        outbox.push(2, InboundKind::StreamSent, 0, &5u64.to_le_bytes());
        let mut out = vec![0; HEAD_LEN + 4];
        assert_eq!(outbox.drain_into(&mut out), HEAD_LEN);
        assert_eq!(outbox.first_len(), Some(HEAD_LEN + 8));
        let mut out = vec![0; 128];
        assert_eq!(outbox.drain_into(&mut out), HEAD_LEN + 8);
        assert!(outbox.is_empty());
    }

    #[test]
    fn moves_big_body_chunks_and_copies_small_ones() {
        let mut outbox = Outbox::default();
        outbox.push_body_chunk(1, b"tiny".to_vec());
        outbox.push_body_chunk(1, vec![7; BODY_EXTERNAL_MIN]);
        let mut out = vec![0; 256];
        let len = outbox.drain_into(&mut out);
        let small = RecordHead::read(&out);
        assert!(!small.has_external_body());
        assert_eq!(&out[HEAD_LEN..small.record_len()], b"tiny");
        let big_at = small.record_len();
        let big = RecordHead::read(&out[big_at..]);
        assert!(big.has_external_body());
        assert_eq!(big.flags >> request_flags::KIND_SHIFT, 6);
        assert_eq!(big_at + big.record_len(), len);
        // SAFETY: just leaked by `push_body_chunk`.
        let bytes = unsafe { ExternalBody::take(&out[big_at + HEAD_LEN..len]) };
        assert_eq!(bytes, vec![7; BODY_EXTERNAL_MIN]);
    }

    #[test]
    fn frees_external_bodies_that_never_reached_dart() {
        let mut outbox = Outbox::default();
        outbox.push(1, InboundKind::WebSocketBinary, 0, &vec![0; EXTERNAL_MIN]);
        outbox.push_body_chunk(2, vec![0; BODY_EXTERNAL_MIN]);
        drop(outbox); // must not leak; run under miri or a leak checker
    }
}
