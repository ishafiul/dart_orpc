//! WebSockets: the upgrade, messages both ways, pings.

use std::io::ErrorKind;
use std::time::Duration;

use bytes::Bytes;
use tungstenite::protocol::frame::coding::CloseCode;
use tungstenite::protocol::{CloseFrame, Role, WebSocketConfig, WebSocketContext};
use tungstenite::{Error as WsError, Message, Utf8Bytes};

use super::EventLoop;
use crate::connection::Connection;
use crate::http::render::{AnswerFraming, BodyLength, render_answer, render_head};
use crate::limits::{
    MAX_TIMEOUT, READ_ROOM, WS_HOLD, WS_OUT_MAX, WS_READ, WS_SENT_REPORT, WS_UNACKED,
};
use crate::protocol::kinds::{InboundKind, OutboundKind};
use crate::protocol::response_record::ResponseRecord;
use crate::websocket::{ABNORMAL_CLOSURE, SocketIo, WebSocketState, close_frame, close_parts};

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
            let config = WebSocketConfig::default()
                .max_message_size(Some(ws.max_message))
                .max_frame_size(Some(ws.max_message))
                .read_buffer_size(READ_ROOM)
                .write_buffer_size(0);
            ws.context = WebSocketContext::from_partially_read(early, Role::Server, Some(config));
            ws.live = true;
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
        let mut timer_started = false;
        while write_buf.len() - *write_pos < WS_HOLD
            && ws.closing_since.is_none()
            && let Some(message) = ws.queue.pop_front()
        {
            ws.queued_bytes = ws.queued_bytes.saturating_sub(message.len());
            if matches!(message, Message::Text(_) | Message::Binary(_)) {
                ws.unreported += message.len();
            }
            let mut io = SocketIo {
                link: &mut *link,
                out: &mut *write_buf,
                read_budget: 0,
            };
            if let Message::Close(frame) = message {
                let _ = ws.context.close(&mut io, frame);
                ws.closing_since = Some(now);
                ws.queue.clear();
                ws.queued_bytes = 0;
                timer_started = true;
            } else {
                if matches!(message, Message::Ping(_)) {
                    ws.awaiting_pong = true;
                    ws.ping_due = ws.ping_interval.map(|interval| now + interval);
                    timer_started = true;
                }
                let _ = ws.context.write(&mut io, message);
            }
        }
        if ws.unreported >= WS_SENT_REPORT {
            let sent = std::mem::take(&mut ws.unreported) as u64;
            self.outbox
                .push(ws.id, InboundKind::WebSocketSent, 0, &sent.to_le_bytes());
        }
        timer_started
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
            read_budget: WS_READ,
        };
        let mut read_again = false;
        let ending = loop {
            if self.outbox.unacked_websocket_bytes() > WS_UNACKED {
                // Dart is behind: read on after its ack.
                ws.paused = true;
                self.paused_websockets.push(index);
                break None;
            }
            if io.out.len() - *write_pos > WS_OUT_MAX {
                // The client does not read (e.g. pongs): read on once written.
                ws.paused = true;
                break None;
            }
            match ws.context.read(&mut io) {
                Ok(Message::Text(text)) => {
                    self.outbox
                        .push(ws.id, InboundKind::WebSocketText, 0, text.as_bytes());
                }
                Ok(Message::Binary(data)) => {
                    self.outbox
                        .push(ws.id, InboundKind::WebSocketBinary, 0, &data);
                }
                // The peer's close, or its answer to ours; tungstenite replies.
                Ok(Message::Close(frame)) => {
                    if ws.close_status.is_none() {
                        ws.close_status = Some(close_parts(frame));
                    }
                }
                Ok(Message::Pong(data)) if data.is_empty() && ws.awaiting_pong => {
                    ws.awaiting_pong = false;
                    ws.ping_due = ws.ping_interval.map(|interval| self.now + interval);
                }
                Ok(_) => {} // tungstenite answers pings itself
                Err(WsError::Io(e)) if e.kind() == ErrorKind::WouldBlock => {
                    read_again = io.read_budget == 0;
                    break None;
                }
                Err(WsError::Io(e)) if e.kind() == ErrorKind::Interrupted => {}
                Err(WsError::ConnectionClosed | WsError::AlreadyClosed) => break Some(None),
                Err(WsError::Capacity(_)) => break Some(Some(CloseCode::Size)),
                Err(WsError::Utf8(_)) => break Some(Some(CloseCode::Invalid)),
                Err(WsError::Protocol(
                    tungstenite::error::ProtocolError::ResetWithoutClosingHandshake,
                )) => {
                    return self.kill(index);
                }
                Err(WsError::Protocol(_)) => break Some(Some(CloseCode::Protocol)),
                Err(_) => return self.kill(index),
            }
        };
        match ending {
            None => {}
            // The close handshake is over: close once the last frame is out.
            Some(None) => connection.shut = true,
            // The client broke the protocol: send `code` and close.
            Some(Some(code)) => {
                if let Some(ws) = connection.websocket.as_mut() {
                    ws.close_status = Some((u16::from(code), Vec::new()));
                    let mut io = SocketIo {
                        link: &mut connection.link,
                        out: &mut connection.write_buf,
                        read_budget: 0,
                    };
                    let _ = ws.context.close(&mut io, close_frame(code));
                }
                connection.shut = true;
            }
        }
        self.service(index);
        if read_again {
            self.queue(index);
        }
    }

    /// A message or the close from Dart for a WebSocket.
    pub(super) fn websocket_send(&mut self, record: &ResponseRecord<'_>) {
        let id = record.id;
        let Some(&index) = self.websockets.get(&id) else {
            return;
        };
        let Some(ws) = self
            .connections
            .get_mut(index)
            .and_then(|c| c.websocket.as_mut())
        else {
            return;
        };
        if ws.told_dart || ws.closing_since.is_some() {
            return;
        }
        let message = match record.kind {
            OutboundKind::WebSocketText => match Utf8Bytes::try_from(record.body.to_vec()) {
                Ok(text) => Message::Text(text),
                Err(_) => return, // Dart always sends UTF-8
            },
            OutboundKind::WebSocketBinary => Message::Binary(Bytes::copy_from_slice(record.body)),
            _ => Message::Close((record.status != 0).then(|| {
                CloseFrame {
                    code: CloseCode::from(record.status),
                    reason: Utf8Bytes::try_from(record.body.to_vec())
                        .unwrap_or_else(|_| Utf8Bytes::from_static("")),
                }
            })),
        };
        if !matches!(message, Message::Close(_)) && ws.queued_bytes + message.len() > ws.queue_cap {
            // The client reads too slowly: close with 1008, drop the queue.
            ws.queue.clear();
            ws.queued_bytes = 0;
            ws.close_status = Some((1008, Vec::new()));
            ws.told_dart = true;
            self.outbox
                .push(id, InboundKind::WebSocketClosed, 1008, b"");
            let connection = &mut self.connections[index];
            if connection.is_live_websocket() && connection.pending() > 0 {
                self.dead.push(index);
                return;
            }
            if let Some(ws) = connection.websocket.as_mut() {
                ws.queue
                    .push_back(Message::Close(close_frame(CloseCode::Policy)));
            }
            connection.shut = true;
        } else {
            ws.queued_bytes += message.len();
            ws.queue.push_back(message);
        }
        self.touch(index);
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
        }
    }

    pub(super) fn websocket_ping_interval(&mut self, record: &ResponseRecord<'_>) {
        let (Some(&index), Some(milliseconds)) =
            (self.websockets.get(&record.id), record.body_word(0))
        else {
            return;
        };
        if let Some(ws) = self.connections[index].websocket.as_mut() {
            let interval = Duration::from_millis(milliseconds).min(MAX_TIMEOUT);
            ws.ping_interval = (!interval.is_zero()).then_some(interval);
            ws.ping_due = ws.ping_interval.map(|interval| self.now + interval);
            ws.awaiting_pong = false;
            ws.queue
                .retain(|message| !matches!(message, Message::Ping(_)));
        }
        self.arm_timer(index);
    }

    pub(super) fn websocket_ping(&mut self, index: usize) {
        let connection = &mut self.connections[index];
        let Some(ws) = connection.websocket.as_mut() else {
            return;
        };
        if ws.awaiting_pong {
            ws.ping_due = None;
            ws.queue.clear();
            ws.queued_bytes = 0;
            ws.queue
                .push_back(Message::Close(close_frame(CloseCode::Away)));
            if connection.pending() > 0 {
                self.kill(index);
                return;
            }
            connection.shut = true;
        } else {
            ws.ping_due = None;
            ws.queue.push_front(Message::Ping(Bytes::new()));
        }
        self.service(index);
    }
}
