//! A request body that Dart gets in chunks, as it arrives.

use std::task::{Context, Poll};
use std::time::Instant;

use h2::RecvStream;

use super::Turn;
use crate::limits::Limits;
use crate::protocol::kinds::InboundKind;
use crate::protocol::outbox::Outbox;

/// Frames of a body are put together up to about this size for Dart.
const CHUNK: usize = 64 * 1024;

/// The rest of a request body whose request Dart already has. It goes on
/// when the answer comes first, as over HTTP/1.1. Dart always gets one
/// [`InboundKind::RequestBodyEnd`] for it.
pub(super) struct Upload {
    pub(super) recv: RecvStream,
    /// Bytes received so far, which count for the connection's buffer limit:
    /// Dart may still hold them.
    pub(super) received: usize,
    pub(super) max: usize,
    /// When the body began, for the minimum body rate.
    pub(super) started: Instant,
    /// When the last body bytes came, for the body timeout.
    pub(super) since: Instant,
    /// Since when Dart wants no more: its reader is behind. The client then
    /// gets no window for more.
    pub(super) held: Option<Instant>,
}

impl Upload {
    /// When the body times out. Never while Dart holds it.
    pub(super) fn due(&self, limits: &Limits) -> Option<Instant> {
        self.held
            .is_none()
            .then(|| limits.body_due(self.started, self.since, self.received))
    }

    /// Dart's reader is behind, or caught up.
    pub(super) fn hold(&mut self, held: bool, now: Instant) {
        if held {
            self.held.get_or_insert(now);
        } else if let Some(since) = self.held.take() {
            // The wait was not the client's.
            self.started += now.saturating_duration_since(since);
            self.since = now;
        }
    }

    /// Gives Dart what arrived for request `id`. None when the body ended:
    /// whole, over the size limit (413), too slow (408), cut by the client
    /// (400), or over the connection's buffer limit (503).
    pub(super) fn progress(
        mut self,
        id: u64,
        cx: &mut Context<'_>,
        turn: &mut Turn<'_>,
        buffered: &mut usize,
    ) -> Option<Self> {
        if self.held.is_some() {
            return Some(self);
        }
        let mut chunk = Vec::new();
        let end = loop {
            match self.recv.poll_data(cx) {
                Poll::Ready(Some(Ok(data))) => {
                    let _ = self.recv.flow_control().release_capacity(data.len());
                    if self.received + data.len() > self.max {
                        break Some(413);
                    }
                    if *buffered + data.len() > turn.limits.h2_buffer() {
                        break Some(503);
                    }
                    self.received += data.len();
                    *buffered += data.len();
                    self.since = turn.now;
                    chunk.extend_from_slice(&data);
                    if chunk.len() >= CHUNK {
                        turn.outbox.push_body_chunk(id, std::mem::take(&mut chunk));
                    }
                }
                Poll::Ready(Some(Err(_))) => break Some(400),
                Poll::Ready(None) => break Some(0),
                Poll::Pending if self.due(turn.limits).is_some_and(|at| at <= turn.now) => {
                    break Some(408);
                }
                Poll::Pending => break None,
            }
        };
        if !chunk.is_empty() {
            turn.outbox.push_body_chunk(id, chunk);
        }
        let Some(status) = end else {
            return Some(self);
        };
        *buffered -= self.received;
        Self::ended(id, status, turn.outbox);
        None
    }

    /// Tells Dart that the body of request `id` ended.
    pub(super) fn ended(id: u64, status: u16, outbox: &mut Outbox) {
        outbox.push(id, InboundKind::RequestBodyEnd, status, b"");
    }
}
