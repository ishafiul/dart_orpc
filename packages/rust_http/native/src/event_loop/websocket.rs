//! WebSockets: the upgrade, messages both ways, pings.

use super::EventLoop;
use crate::connection::Connection;
use crate::http::render::{AnswerFraming, BodyLength, render_answer, render_head};
use crate::limits::{WS_READ, WS_UNACKED};
use crate::protocol::kinds::InboundKind;
use crate::protocol::response_record::ResponseRecord;
use crate::websocket::{ABNORMAL_CLOSURE, ReadEnd, Sent, SocketIo, WebSocketState};

impl EventLoop {
    pub(super) fn accept_websocket(
        &mut self,
        index: usize,
        position: usize,
        record: &ResponseRecord<'_>,
        framing: AnswerFraming,
    ) {
        let date = self.date.bytes();
        let connection = &mut self.connections[index];
        let slot = &mut connection.slots[position];
        slot.done = true;
        let key = slot.request.websocket_key.take();
        let (Some(key), Some(ws_id), Some(max)) = (key, record.body_word(0), record.body_word(1))
        else {
            // Dart accepted a request that cannot upgrade.
            let mut out = Vec::new();
            render_answer(&mut out, 400, b"", b"", date, framing);
            connection.put(position, &out, 0);
            if let Some(ws_id) = record.body_word(0) {
                self.outbox
                    .push(ws_id, InboundKind::WebSocketClosed, ABNORMAL_CLOSURE, b"");
            }
            return;
        };
        slot.upgrade = true;
        let max = usize::try_from(max.min(u64::from(u32::MAX))).unwrap_or(usize::MAX);
        let accept = tungstenite::handshake::derive_accept_key(&key);
        let extra = format!(
            "upgrade: websocket\r\nconnection: Upgrade\r\nsec-websocket-accept: {accept}\r\n"
        );
        let mut out = Vec::new();
        render_head(
            &mut out,
            101,
            record.lines,
            extra.as_bytes(),
            date,
            framing,
            BodyLength::None,
        );
        connection.put(position, &out, 0);
        connection.websocket = Some(Box::new(WebSocketState::new(ws_id, max)));
        self.websockets.insert(ws_id, index);
    }

    /// Starts the WebSocket once its `101` answer is in the write buffer.
    /// What the client sent early goes to the WebSocket first.
    pub(super) fn switch_to_websocket(&mut self, index: usize) {
        let connection = &mut self.connections[index];
        connection.switch_to_websocket = false;
        let early = connection.read_buf[connection.read_pos..connection.read_len].to_vec();
        connection.read_pos = 0;
        connection.read_len = 0;
        connection.read_buf = Vec::new();
        if let Some(ws) = connection.websocket.as_mut() {
            ws.go_live(early);
        }
        connection.paused = false;
        connection.queued = true;
        self.ready.push_back(index);
    }

    /// Turns queued messages into frames while the write buffer has room.
    /// Returns whether a ping or the close started a wait for the client.
    pub(super) fn write_websocket_messages(&mut self, index: usize) -> bool {
        let now = self.now;
        let connection = &mut self.connections[index];
        if !connection.is_live_websocket() {
            return false;
        }
        let Connection {
            websocket,
            link,
            write_buf,
            write_pos,
            ..
        } = connection;
        let Some(ws) = websocket.as_mut() else {
            return false;
        };
        let mut io = SocketIo {
            link,
            out: write_buf,
            sent: *write_pos,
            read_budget: 0,
        };
        ws.write_messages(&mut io, &mut self.outbox, now)
    }

    /// Reads WebSocket frames; messages go to Dart.
    pub(super) fn websocket_read(&mut self, index: usize) {
        let connection = &mut self.connections[index];
        let Connection {
            websocket,
            link,
            write_buf,
            write_pos,
            ..
        } = connection;
        let Some(ws) = websocket.as_mut() else { return };
        let mut io = SocketIo {
            link,
            out: write_buf,
            sent: *write_pos,
            read_budget: WS_READ,
        };
        let end = ws.read_messages(&mut io, &mut self.outbox, self.now);
        match end {
            ReadEnd::Waiting | ReadEnd::BudgetSpent => {}
            ReadEnd::DartBehind => self.paused_websockets.push(index),
            // Close once the last frame is out.
            ReadEnd::Closed => connection.shut = true,
            ReadEnd::Broken => return self.kill(index),
        }
        self.service(index);
        if end == ReadEnd::BudgetSpent {
            self.queue(index);
        }
    }

    /// A message or the close from Dart for a WebSocket.
    pub(super) fn websocket_send(&mut self, record: &ResponseRecord<'_>) {
        let Some(&index) = self.websockets.get(&record.id) else {
            let (http2, mut turn) = self.http2_turn();
            http2.websocket_send(record, &mut turn);
            return;
        };
        let Some(connection) = self.connections.get_mut(index) else {
            return;
        };
        let Some(ws) = connection.websocket.as_mut() else {
            return;
        };
        match ws.send(record, &mut self.outbox) {
            Sent::Ignored => return,
            Sent::Queued => {}
            Sent::QueueFull if connection.is_live_websocket() && connection.pending() > 0 => {
                self.dead.push(index);
                return;
            }
            Sent::QueueFull => connection.shut = true,
        }
        self.touch(index);
    }

    /// Dart's listener of WebSocket `id` is behind, or caught up.
    pub(super) fn hold_websocket(&mut self, id: u64, held: bool) {
        let Some(&index) = self.websockets.get(&id) else {
            self.http2.hold_websocket(id, held, self.now);
            return;
        };
        let now = self.now;
        let Some(ws) = self
            .connections
            .get_mut(index)
            .and_then(|c| c.websocket.as_mut())
        else {
            return;
        };
        ws.hold(held, now);
        if !held {
            ws.paused = false;
            self.queue(index);
            self.arm_timer(index);
        }
    }

    pub(super) fn acknowledge(&mut self, bytes: u64) {
        let before = self.outbox.unacked_websocket_bytes();
        self.outbox
            .acknowledge(usize::try_from(bytes).unwrap_or(usize::MAX));
        if before > WS_UNACKED && self.outbox.unacked_websocket_bytes() <= WS_UNACKED {
            for index in std::mem::take(&mut self.paused_websockets) {
                if let Some(ws) = self
                    .connections
                    .get_mut(index)
                    .and_then(|c| c.websocket.as_mut())
                {
                    ws.paused = false;
                    self.queue(index);
                }
            }
            self.http2.resume_websockets();
        }
    }

    pub(super) fn websocket_ping_interval(&mut self, record: &ResponseRecord<'_>) {
        let Some(milliseconds) = record.body_word(0) else {
            return;
        };
        let Some(&index) = self.websockets.get(&record.id) else {
            self.http2
                .websocket_ping_interval(record.id, milliseconds, self.now);
            return;
        };
        if let Some(ws) = self.connections[index].websocket.as_mut() {
            ws.set_ping_interval(milliseconds, self.now);
        }
        self.arm_timer(index);
    }

    pub(super) fn websocket_ping(&mut self, index: usize) {
        let connection = &mut self.connections[index];
        let Some(ws) = connection.websocket.as_mut() else {
            return;
        };
        if !ws.ping() {
            if connection.pending() > 0 {
                self.kill(index);
                return;
            }
            connection.shut = true;
        }
        self.service(index);
    }
}
