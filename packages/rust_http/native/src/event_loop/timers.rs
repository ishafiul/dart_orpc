//! The timers of the connections: one live heap entry each.

use std::cmp::Reverse;
use std::time::Instant;

use super::EventLoop;
use crate::connection::Due;

impl EventLoop {
    /// The time of the next timer, if any.
    #[must_use]
    pub fn next_timer(&self) -> Option<Instant> {
        let timer = self.timers.peek().map(|entry| entry.0.0);
        let timer = match (timer, self.http2.next_deadline(&self.limits)) {
            (Some(a), Some(b)) => Some(a.min(b)),
            (a, b) => a.or(b),
        };
        match (timer, self.accept_retry_at) {
            (Some(a), Some(b)) => Some(a.min(b)),
            (a, b) => a.or(b),
        }
    }

    /// Makes sure the timer of `index` fires by its next due time.
    pub(super) fn arm_timer(&mut self, index: usize) {
        let limits = self.limits;
        let now = self.now;
        let Some(connection) = self.connections.get_mut(index) else {
            return;
        };
        let at = connection
            .due(&limits)
            .map_or(now + limits.idle_timeout, |due| due.0);
        if connection.timer.is_none_or(|timer| at < timer) {
            connection.timer = Some(at);
            self.timers.push(Reverse((at, index)));
        }
    }

    pub(super) fn run_timers(&mut self) {
        let now = self.now;
        if !self.http2.is_empty() {
            self.http2.expire(now, &self.limits);
        }
        if self.accept_retry_at.is_some_and(|at| at <= now) {
            self.accept_retry_at = None;
            self.accept_pending = true;
        }
        while let Some(&Reverse((at, index))) = self.timers.peek() {
            if at > now {
                break;
            }
            self.timers.pop();
            let limits = self.limits;
            let Some(connection) = self.connections.get_mut(index) else {
                continue;
            };
            if connection.timer != Some(at) {
                continue; // a stale entry
            }
            connection.timer = None;
            if let Some((due_at, what)) = connection.due(&limits)
                && due_at <= now
            {
                match what {
                    Due::Body => {
                        if connection.streaming_body.is_some() {
                            connection.end_streaming_body(&mut self.outbox, 408);
                        } else {
                            connection.reject(408, self.date.bytes());
                        }
                        self.service(index);
                    }
                    Due::WebSocketPing => self.websocket_ping(index),
                    _ => self.kill(index),
                }
            }
            self.arm_timer(index);
        }
    }
}
