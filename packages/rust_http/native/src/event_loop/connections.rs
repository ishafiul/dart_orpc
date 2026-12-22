//! The life of a connection: its queues, its writes and its end.

use std::net::Shutdown;

use super::EventLoop;
use crate::limits::{WS_HOLD, WS_UNACKED};
use crate::protocol::kinds::InboundKind;
use crate::websocket::ABNORMAL_CLOSURE;

impl EventLoop {
    /// Gives a connection a turn to read.
    pub(super) fn queue(&mut self, index: usize) {
        if let Some(connection) = self.connections.get_mut(index)
            && !connection.queued
        {
            connection.queued = true;
            self.ready.push_back(index);
        }
    }

    /// Marks a connection whose answers changed, for
    /// [`EventLoop::flush_touched`].
    pub(super) fn touch(&mut self, index: usize) {
        if let Some(connection) = self.connections.get_mut(index)
            && !connection.touched
        {
            connection.touched = true;
            self.touched.push(index);
        }
    }

    /// Serves every touched connection once, however many records it got.
    pub(super) fn flush_touched(&mut self) {
        while let Some(index) = self.touched.pop() {
            if let Some(connection) = self.connections.get_mut(index) {
                connection.touched = false;
                connection.advance_slots();
                self.service(index);
            }
        }
        self.kill_dead();
    }

    /// After a change to a connection: switches to the WebSocket, hands it
    /// queued messages, writes, starts the lingering close or closes it,
    /// and queues it again when it can read on.
    pub(super) fn service(&mut self, index: usize) {
        let Some(connection) = self.connections.get(index) else {
            return;
        };
        if connection.switch_to_websocket {
            self.switch_to_websocket(index);
        }
        let websocket_timer_started = self.write_websocket_messages(index);
        let Some(wait_starts) = self.write_out(index) else {
            self.kill(index);
            return;
        };
        let connection = &self.connections[index];
        if connection.pending() == 0
            && connection.is_live_websocket()
            && connection
                .websocket
                .as_ref()
                .is_some_and(|ws| !ws.queue.is_empty())
        {
            return self.service(index);
        }
        let mut read_on = self.resume_reading(index);
        let connection = &mut self.connections[index];
        let mut linger_starts = false;
        // With TLS, the close_notify alert goes out before the write side
        // shuts; when the socket is full, this waits for the next write.
        if connection.pending() == 0
            && connection.shut
            && connection.linger.is_none()
            && connection.websocket.is_none()
            && !self.stopped
        {
            connection.link.notify_close();
        }
        if connection.pending() == 0 && connection.shut && connection.linger.is_none() {
            if self.stopped || connection.websocket.is_some() {
                self.kill(index);
                return;
            }
            let _ = connection.link.shutdown(Shutdown::Write);
            connection.linger = Some((self.now, 0));
            connection.paused = false;
            linger_starts = true;
            read_on = true;
        } else if connection.is_finished() {
            self.kill(index);
            return;
        }
        if read_on {
            self.queue(index);
        }
        if linger_starts || websocket_timer_started || wait_starts {
            self.arm_timer(index);
        }
    }

    /// Writes what waits, reports the stream parts that went out and keeps
    /// the write times. Returns whether the wait for a full socket starts
    /// now, or `None` when the socket is broken.
    fn write_out(&mut self, index: usize) -> Option<bool> {
        let now = self.now;
        let connection = &mut self.connections[index];
        let before = connection.written;
        if connection.pending() > 0 && !connection.flush() {
            return None;
        }
        let wait_starts = connection.stuck_since.is_none() && connection.pending() > 0;
        while let Some(&(end, stream, count)) = connection.stream_marks.front() {
            if end > connection.written {
                break;
            }
            connection.stream_marks.pop_front();
            self.outbox
                .push(stream, InboundKind::StreamSent, 0, &count.to_le_bytes());
        }
        if connection.pending() == 0 {
            connection.stuck_since = None;
            if connection.written > before && connection.slots.is_empty() {
                // The last answer is out: the idle time starts now.
                connection.idle_since = now;
            }
        } else if connection.written > before || connection.stuck_since.is_none() {
            connection.stuck_since = Some(now);
        }
        Some(wait_starts)
    }

    /// Ends the pause of a connection or WebSocket that has room again.
    /// Returns whether it reads on.
    fn resume_reading(&mut self, index: usize) -> bool {
        let connection = &mut self.connections[index];
        let mut read_on = false;
        if connection.paused
            && (connection.body.is_some() || (!connection.closing && connection.can_parse()))
            && connection.linger.is_none()
            && !connection.is_live_websocket()
        {
            connection.paused = false;
            read_on = true;
        }
        let pending = connection.pending();
        if let Some(ws) = connection.websocket.as_mut()
            && ws.paused
            && pending < WS_HOLD
            && self.outbox.unacked_websocket_bytes() <= WS_UNACKED
        {
            ws.paused = false;
            read_on = true;
        }
        read_on
    }

    /// Closes a connection now and tells Dart about its streams and
    /// WebSocket.
    pub(super) fn kill(&mut self, index: usize) {
        let Some(mut connection) = self.connections.try_remove(index) else {
            return;
        };
        let _ = self.poll.registry().deregister(&mut connection.link.socket);
        connection.tell_requests_gone(index, &mut self.outbox);
        connection.end_streaming_body(&mut self.outbox, 400);
        for slot in &connection.slots {
            if let Some((stream, _)) = slot.stream
                && self.streams.remove(&stream).is_some()
            {
                self.outbox.push(stream, InboundKind::StreamGone, 0, b"");
            }
        }
        if let Some(ws) = connection.websocket {
            self.websockets.remove(&ws.id);
            if !ws.told_dart {
                let (code, reason) = ws.close_status.unwrap_or((ABNORMAL_CLOSURE, Vec::new()));
                self.outbox
                    .push(ws.id, InboundKind::WebSocketClosed, code, &reason);
            }
        }
    }

    /// Closes the connections marked as dead.
    pub(super) fn kill_dead(&mut self) {
        while let Some(index) = self.dead.pop() {
            self.kill(index);
        }
    }
}
