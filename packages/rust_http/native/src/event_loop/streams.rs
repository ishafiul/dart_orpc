//! Streamed answer bodies.

use super::EventLoop;
use crate::connection::StreamTail;
use crate::http::parse_length;
use crate::http::render::{AnswerFraming, BodyLength, LAST_CHUNK, render_head, render_part};
use crate::protocol::kinds::InboundKind;
use crate::protocol::response_record::ResponseRecord;

impl EventLoop {
    pub(super) fn start_stream(
        &mut self,
        index: usize,
        position: usize,
        record: &ResponseRecord<'_>,
        mut framing: AnswerFraming,
    ) {
        let date = self.date.bytes();
        let connection = &mut self.connections[index];
        let slot = &mut connection.slots[position];
        let Some(stream) = record.body_word(0) else {
            slot.done = true;
            return;
        };
        let first = &record.body[8..];
        // Dart writes `content-length` itself when it knows it. Rust counts
        // the bytes: a wrong count closes the connection, so the rest can
        // not look like the next answer.
        let (length, tail) = match declared_length(record.lines) {
            _ if framing.is_head => (BodyLength::Open, StreamTail::Close),
            DeclaredLength::Exact(count) => (BodyLength::Open, StreamTail::Remaining(count)),
            DeclaredLength::Absent if !framing.http10 => (BodyLength::Chunked, StreamTail::Chunked),
            // An unreadable length, or HTTP/1.0: the close ends the body.
            DeclaredLength::Absent | DeclaredLength::Invalid => {
                framing.close = true;
                slot.request.close = true;
                (BodyLength::Open, StreamTail::Close)
            }
        };
        let mut out = Vec::new();
        render_head(
            &mut out,
            record.status,
            record.lines,
            b"",
            date,
            framing,
            length,
        );
        if framing.is_head {
            slot.done = true;
            connection.put(position, &out, 0);
            self.outbox.push(stream, InboundKind::StreamGone, 0, b"");
            return;
        }
        let sequence = slot.sequence;
        slot.stream = Some((stream, tail));
        connection.put(position, &out, 0);
        self.streams.insert(stream, (index, sequence));
        self.touch(index);
        self.stream_part(stream, first, false, true);
    }

    /// A part, or the end, of the streamed body `stream`.
    pub(super) fn stream_part(&mut self, stream: u64, data: &[u8], end: bool, ok: bool) {
        let Some(&(index, sequence)) = self.streams.get(&stream) else {
            if !self.http2.is_empty() {
                self.http2.stream_part(stream, data, end, ok, self.now);
            }
            return;
        };
        let Some(connection) = self.connections.get_mut(index) else {
            return;
        };
        let Some(position) = connection
            .slots
            .iter()
            .position(|slot| slot.sequence == sequence)
        else {
            return;
        };
        let Some((_, tail)) = connection.slots[position].stream else {
            return;
        };
        let (mut data, mut end, mut ok) = (data, end, ok);
        if let StreamTail::Remaining(left) = tail {
            let count = data.len() as u64;
            if count > left {
                // More than declared: send what was declared, then cut.
                data = &data[..usize::try_from(left).unwrap_or(0)];
                (end, ok) = (true, false);
                self.outbox.push(stream, InboundKind::StreamGone, 0, b"");
            } else if end && count < left {
                ok = false; // too few: the client sees a short body
            }
            connection.slots[position].stream =
                Some((stream, StreamTail::Remaining(left.saturating_sub(count))));
        }
        let chunked = tail == StreamTail::Chunked;
        let mut out = Vec::new();
        render_part(&mut out, data, chunked);
        if end {
            self.streams.remove(&stream);
            let slot = &mut connection.slots[position];
            slot.done = true;
            if !ok {
                slot.request.close = true;
            } else if chunked {
                out.extend_from_slice(LAST_CHUNK);
            }
        }
        connection.put(position, &out, data.len() as u64);
        self.touch(index);
    }
}

/// What Dart's header lines say about the body length.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum DeclaredLength {
    /// No `content-length` line.
    Absent,
    /// A `content-length` that is not a number.
    Invalid,
    /// `content-length: n`.
    Exact(u64),
}

/// Finds the `content-length` among Dart's header lines.
fn declared_length(lines: &[u8]) -> DeclaredLength {
    let found = lines.split(|&c| c == b'\n').find_map(|line| {
        let colon = line.iter().position(|&c| c == b':')?;
        line[..colon]
            .trim_ascii()
            .eq_ignore_ascii_case(b"content-length")
            .then(|| parse_length(&line[colon + 1..]))
    });
    match found {
        None => DeclaredLength::Absent,
        Some(None) => DeclaredLength::Invalid,
        Some(Some(length)) => DeclaredLength::Exact(length),
    }
}
