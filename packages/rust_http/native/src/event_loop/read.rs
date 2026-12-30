//! Reading: each connection gets a turn, requests go to Dart.

use std::io::ErrorKind;

use super::EventLoop;
use crate::connection::{NeedsRoom, ParseContext};
use crate::limits::LINGER_MAX;

impl EventLoop {
    /// Accepts, reads and parses into `inbox`, then adds the messages for
    /// Dart. Returns the bytes written.
    pub(super) fn fill(&mut self, inbox: &mut [u8]) -> Result<usize, NeedsRoom> {
        if self.accept_pending {
            self.accept_all();
        }
        let mut used = 0;
        // One turn per connection per call; one queued again in this call
        // waits for the next, so Dart gets the others' requests first.
        let mut turns = self.ready.len();
        while turns > 0
            && let Some(&index) = self.ready.front()
        {
            turns -= 1;
            if self.turn_without_requests(index) {
                continue;
            }
            let connection = &mut self.connections[index];
            let borrowed = connection.borrow_scratch(&mut self.scratch);
            if !connection.read() {
                connection.return_scratch(&mut self.scratch, borrowed);
                self.ready.pop_front();
                self.kill(index);
                continue;
            }
            if self.starts_http2(index, borrowed) {
                continue;
            }
            let connection = &mut self.connections[index];
            let parsed = connection.parse(&mut ParseContext {
                index,
                out: inbox,
                outbox: &mut self.outbox,
                used: &mut used,
                sequence: &mut self.sequence,
                limits: &self.limits,
                date_line: self.date.bytes(),
                now: self.now,
            });
            connection.return_scratch(&mut self.scratch, borrowed);
            if connection.eof {
                connection.tell_requests_gone(index, &mut self.outbox);
            }
            if let Err(needs) = parsed {
                // Stays queued for the next call.
                if used == 0 {
                    return Err(needs);
                }
                break;
            }
            let connection = &mut self.connections[index];
            connection.queued = false;
            self.ready.pop_front();
            if connection
                .body
                .as_ref()
                .is_some_and(|body| body.last_progress() == self.now)
            {
                self.arm_timer(index);
            }
            self.service(index);
        }
        self.kill_dead();
        self.drive_http2();
        let moved = self.outbox.drain_into(&mut inbox[used..]);
        if moved == 0
            && used == 0
            && let Some(size) = self.outbox.first_len()
        {
            return Err(NeedsRoom(size));
        }
        Ok(used + moved)
    }

    /// The turn of a connection that parses no requests now: it is gone,
    /// lingers, is a WebSocket, closes, or waits for answers or for Dart to
    /// read a body. Takes it off the queue. Returns false, and does nothing, for every other one.
    fn turn_without_requests(&mut self, index: usize) -> bool {
        let Some(connection) = self.connections.get_mut(index) else {
            self.ready.pop_front();
            return true;
        };
        let lingers = connection.linger.is_some();
        let is_websocket = connection.is_live_websocket();
        let held = connection.body_held.is_some();
        let parses =
            !held && (connection.body.is_some() || (!connection.closing && connection.can_parse()));
        if parses && !lingers && !is_websocket {
            return false;
        }
        connection.queued = false;
        self.ready.pop_front();
        if lingers {
            self.linger_read(index);
        } else if is_websocket {
            self.websocket_read(index);
        } else if connection.closing && !held {
            // A closing connection reads no more requests: drop them.
            let borrowed = connection.borrow_scratch(&mut self.scratch);
            let ok = connection.read();
            connection.read_pos = connection.read_len;
            connection.return_scratch(&mut self.scratch, borrowed);
            if connection.eof {
                connection.tell_requests_gone(index, &mut self.outbox);
            }
            let connection = &mut self.connections[index];
            if !ok || connection.is_finished() {
                self.kill(index);
            }
        } else {
            connection.paused = true; // read on once answers go out, or Dart asks
        }
        true
    }

    /// Drops what a closing client still sends.
    fn linger_read(&mut self, index: usize) {
        let connection = &mut self.connections[index];
        let mut sink = [0u8; 16 * 1024];
        loop {
            match connection.link.read_raw(&mut sink) {
                Ok(0) => return self.kill(index),
                Ok(read) => {
                    let dropped = connection.linger.as_mut().map_or(0, |linger| {
                        linger.1 += read;
                        linger.1
                    });
                    if dropped > LINGER_MAX {
                        return self.kill(index);
                    }
                }
                Err(e) if e.kind() == ErrorKind::WouldBlock => return,
                Err(e) if e.kind() == ErrorKind::Interrupted => {}
                Err(_) => return self.kill(index),
            }
        }
    }
}
