//! Dart's answers: finding their request and rendering them.

use super::EventLoop;
use crate::compress::{CompressFor, CompressJob, Compressed};
use crate::h2::H2_ID;
use crate::http::render::render_answer;
use crate::protocol::kinds::{InboundKind, OutboundKind};
use crate::protocol::response_record::{ResponseRecord, ResponseRecords};
use crate::websocket::ABNORMAL_CLOSURE;

impl EventLoop {
    /// Handles the records Dart wrote.
    pub(super) fn respond(&mut self, answers: &[u8]) {
        for record in ResponseRecords::new(answers) {
            match record.kind {
                OutboundKind::Answer
                | OutboundKind::WebSocketAccept
                | OutboundKind::StreamStart => {
                    self.answer(&record);
                }
                OutboundKind::WebSocketText
                | OutboundKind::WebSocketBinary
                | OutboundKind::WebSocketClose => {
                    self.websocket_send(&record);
                }
                OutboundKind::WebSocketAck => self.acknowledge(record.id),
                OutboundKind::WebSocketPingInterval => self.websocket_ping_interval(&record),
                OutboundKind::WebSocketHold => self.hold_websocket(record.id, record.status != 0),
                OutboundKind::RequestBodyHold => {
                    self.hold_request_body(record.id, record.status != 0);
                }
                OutboundKind::StreamPart => self.stream_part(record.id, record.body, false, true),
                OutboundKind::StreamEnd => {
                    self.stream_part(record.id, b"", true, record.status == 0);
                }
            }
        }
        self.flush_touched();
    }

    /// Dart's reader of the body of request `id` is behind, or caught up.
    fn hold_request_body(&mut self, id: u64, held: bool) {
        if id & H2_ID != 0 {
            self.http2.hold_request_body(id, held, self.now);
            return;
        }
        let now = self.now;
        let index = usize::try_from(id >> 32).unwrap_or(usize::MAX);
        let Some(connection) = self.connections.get_mut(index) else {
            return;
        };
        if connection.streaming_body != Some(id) {
            return; // it ended
        }
        if held {
            connection.body_held.get_or_insert(now);
            return;
        }
        let Some(since) = connection.body_held.take() else {
            return;
        };
        if let Some(body) = connection.body.as_mut() {
            body.resume(since, now);
        }
        connection.paused = false;
        self.queue(index);
        self.arm_timer(index);
    }

    /// Finds the unanswered slot of request `id`.
    fn slot_of(&self, id: u64) -> Option<(usize, usize)> {
        let index = usize::try_from(id >> 32).ok()?;
        let sequence = (id & 0xffff_ffff) as u32;
        let connection = self.connections.get(index)?;
        // Sequences count on the whole loop, so a connection's slots are not
        // numbered one after another: search (a connection has a few at most).
        let position = connection
            .slots
            .iter()
            .position(|slot| slot.sequence == sequence)?;
        (!connection.slots[position].answered).then_some((index, position))
    }

    /// An answer for a request: whole, a WebSocket accept or streamed.
    fn answer(&mut self, record: &ResponseRecord<'_>) {
        if record.id & H2_ID != 0 {
            let (http2, mut turn) = self.http2_turn();
            http2.answer(record, &mut turn);
            return;
        }
        let Some((index, position)) = self.slot_of(record.id) else {
            // The client is gone, or a second answer: tell Dart to stop.
            match record.kind {
                OutboundKind::WebSocketAccept => {
                    if let Some(ws) = record.body_word(0) {
                        self.outbox
                            .push(ws, InboundKind::WebSocketClosed, ABNORMAL_CLOSURE, b"");
                    }
                }
                OutboundKind::StreamStart => {
                    if let Some(stream) = record.body_word(0) {
                        self.outbox.push(stream, InboundKind::StreamGone, 0, b"");
                    }
                }
                _ => {}
            }
            return;
        };
        let connection = &mut self.connections[index];
        // The last answer of a closing connection (e.g. a shutdown) says so.
        let last = connection.closing
            && position + 1 == connection.slots.len()
            && connection.body.is_none();
        let slot = &mut connection.slots[position];
        slot.answered = true;
        slot.request.close |= last && slot.request.websocket_key.is_none();
        if record.says_close() {
            slot.request.close = true;
            connection.closing = true;
            if record.kind == OutboundKind::Answer {
                connection.end_streaming_body(&mut self.outbox, 0);
            }
        }
        let slot = &mut connection.slots[position];
        let mut framing = slot.framing();
        framing.lines_say_close = record.says_close();
        match record.kind {
            OutboundKind::Answer
                if record.gzip() && !framing.is_head && !record.body.is_empty() =>
            {
                let job = CompressJob {
                    connection: index,
                    sequence: slot.sequence,
                    status: record.status,
                    lines: record.lines.to_vec(),
                    body: record.body.to_vec(),
                    date_line: self.date.bytes().to_vec(),
                    answer: CompressFor::Http1(framing),
                };
                self.compressor.submit(job);
                return;
            }
            OutboundKind::Answer => {
                slot.done = true;
                let target = if position == 0 {
                    &mut connection.write_buf
                } else {
                    &mut slot.out
                };
                render_answer(
                    target,
                    record.status,
                    record.lines,
                    record.body,
                    self.date.bytes(),
                    framing,
                );
            }
            OutboundKind::WebSocketAccept => {
                self.accept_websocket(index, position, record, framing);
            }
            _ => self.start_stream(index, position, record, framing),
        }
        self.touch(index);
    }

    /// Puts finished gzip jobs in their slots.
    pub(super) fn take_compressed(&mut self) {
        for answer in self.compressor.take_done() {
            let bytes = match answer.answer {
                Compressed::Http1(bytes) => bytes,
                Compressed::Http2(parts) => {
                    self.http2.compressed(
                        answer.connection,
                        answer.sequence,
                        parts,
                        self.date.bytes(),
                        self.now,
                    );
                    continue;
                }
            };
            let Some(connection) = self.connections.get_mut(answer.connection) else {
                continue;
            };
            let Some(position) = connection
                .slots
                .iter()
                .position(|slot| slot.sequence == answer.sequence)
            else {
                continue;
            };
            connection.slots[position].done = true;
            connection.put(position, &bytes, 0);
            self.touch(answer.connection);
        }
        self.flush_touched();
    }
}
