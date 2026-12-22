//! Handing connections to HTTP/2, and driving those.

use mio::{Interest, Token};

use super::{EventLoop, H2_TOKEN};
use crate::h2::{Http2, Preface, Turn};

impl EventLoop {
    /// After a read: moves connection `index` to HTTP/2 when it starts it,
    /// or waits for the rest of the preface. Returns whether the
    /// connection is done for this turn.
    pub(super) fn starts_http2(&mut self, index: usize, borrowed: bool) -> bool {
        let connection = &mut self.connections[index];
        match connection.http2_start() {
            Preface::Yes => {
                connection.return_scratch(&mut self.scratch, borrowed);
                self.ready.pop_front();
                self.switch_to_http2(index);
                true
            }
            Preface::Partial => {
                // The rest of the preface comes with the next read.
                connection.return_scratch(&mut self.scratch, borrowed);
                connection.queued = false;
                self.ready.pop_front();
                true
            }
            Preface::No => false,
        }
    }

    /// Polls the HTTP/2 connections that have work.
    pub(super) fn drive_http2(&mut self) {
        if self.http2.is_empty() {
            return;
        }
        let (http2, mut turn) = self.http2_turn();
        http2.drive(&mut turn);
    }

    /// The HTTP/2 connections, and what they need from the loop.
    pub(super) fn http2_turn(&mut self) -> (&mut Http2, Turn<'_>) {
        let turn = Turn {
            outbox: &mut self.outbox,
            limits: &self.limits,
            compressor: &mut self.compressor,
            date_line: self.date.bytes(),
            now: self.now,
            draining: self.draining,
        };
        (&mut self.http2, turn)
    }

    /// Moves connection `index` to HTTP/2: TLS negotiated `h2`, or the
    /// client sent the HTTP/2 preface. What it read so far goes first.
    pub(super) fn switch_to_http2(&mut self, index: usize) {
        let Some(mut connection) = self.connections.try_remove(index) else {
            return;
        };
        let token = Token(H2_TOKEN + self.http2.next_index());
        if self
            .poll
            .registry()
            .reregister(
                &mut connection.link.socket,
                token,
                Interest::READABLE | Interest::WRITABLE,
            )
            .is_err()
        {
            return;
        }
        let early = connection.read_buf[connection.read_pos..connection.read_len].to_vec();
        self.http2
            .add(connection.link, early, connection.peer, self.now);
    }
}
