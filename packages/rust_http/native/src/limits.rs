//! Limits of the server. Each one keeps a slow or hostile peer from making
//! memory or time grow without bound.

use std::time::{Duration, Instant};

/// Max size of a request line plus headers. Bigger gets 431.
pub const MAX_HEAD: usize = 16 * 1024;
/// Max number of request headers. More gets 431.
pub const MAX_HEADERS: usize = 100;
/// Max length of a chunk size line. Longer gets 400.
pub const MAX_CHUNK_LINE: usize = 1024;
/// Bytes a too big body may still send before the connection is closed,
/// so the client reads the 413 instead of a reset.
pub const DRAIN_MAX: usize = 64 * 1024 * 1024;
/// Most memory reserved up front for a body. `Content-Length` comes from
/// the client, so a bigger body grows the buffer only as bytes arrive.
pub const MAX_RESERVE: usize = 64 * 1024;
/// A WebSocket message this big or bigger moves to Dart without a copy.
pub const EXTERNAL_MIN: usize = 64 * 1024;
/// A request body or streamed body chunk this big or bigger moves to Dart
/// without a copy. A smaller one is copied into Dart's batch, from which
/// Dart copies it again (out of the native inbox, and once more when an
/// async handler keeps the request). Set with `benchmark/run.sh`: moving
/// gained nothing at 8 KiB, about 10% at 16 KiB, and 2.4x for streamed
/// 64 KiB to 100 KiB bodies.
pub const BODY_EXTERNAL_MIN: usize = 16 * 1024;
/// Free room kept in a read buffer before a read.
pub const READ_ROOM: usize = 16 * 1024;
/// The least body bytes an HTTP/2 connection may buffer across its
/// streams; see [`Limits::h2_buffer`].
pub const H2_BUFFER_MIN: usize = 16 << 20;
/// Most requests of one connection that wait for an answer.
pub const MAX_INFLIGHT: usize = 64;
/// Most answer bytes of one connection waiting to be written before Rust
/// stops reading that connection.
pub const MAX_PENDING: usize = 1 << 20;
/// A write buffer this large is shrunk once written.
pub const BIG_WRITE_BUFFER: usize = 1 << 20;
/// A write buffer above this capacity is freed once empty.
pub const KEEP_WRITE_BUFFER: usize = 64 * 1024;
/// How long a closing connection drops what the client still sends.
pub const LINGER: Duration = Duration::from_secs(1);
/// Most bytes dropped during a lingering close.
pub const LINGER_MAX: usize = 1 << 20;
/// Backlog asked for each listening socket. The OS caps it at its own
/// maximum (`net.core.somaxconn` on Linux, `kern.ipc.somaxconn` on macOS),
/// so a burst of new clients waits in the queue instead of being refused.
pub const LISTEN_BACKLOG: i32 = 65_535;
/// Most connections accepted in one turn. The rest wait for the next turn,
/// so a burst of new clients cannot hold up the requests of open ones.
pub const MAX_ACCEPTS_PER_TURN: usize = 512;
/// Wait before accepting again after an accept error or at the limit.
pub const ACCEPT_RETRY: Duration = Duration::from_millis(10);
/// How long a write may make no progress before the peer counts as gone.
pub const SEND_WAIT: Duration = Duration::from_secs(30);
/// How long a closing WebSocket waits for the peer's close frame.
pub const CLOSE_WAIT: Duration = Duration::from_secs(5);
/// Write bytes a WebSocket may have pending before more messages wait.
pub const WS_HOLD: usize = 64 * 1024;
/// Most bytes read from one WebSocket per turn.
pub const WS_READ: usize = 256 * 1024;
/// Pending writes (e.g. pongs) above which frames of a WebSocket are not
/// read.
pub const WS_OUT_MAX: usize = 4 * WS_HOLD;
/// The send queue of one WebSocket holds at least this many bytes.
pub const WS_MIN_QUEUE: usize = 1 << 20;
/// Sent bytes of one WebSocket reported to Dart at once. Dart waits when
/// twice as many are unreported (`RustWebSocket.sendWindow`), so it must be
/// at most half of that.
pub const WS_SENT_REPORT: usize = 128 * 1024;
/// Client message bytes Dart may leave unacknowledged before Rust stops
/// reading WebSocket frames.
pub const WS_UNACKED: usize = 8 << 20;
/// How often an idle Windows server that shares its port checks for new
/// connections; see `EventLoop::new`.
pub const SHARED_ACCEPT_POLL: Duration = Duration::from_millis(5);
/// How often the idle helper checks that the isolate is alive.
pub const PROBE: Duration = Duration::from_millis(100);
/// Upper bound for configured timeouts, so `Instant + timeout` never
/// overflows.
pub const MAX_TIMEOUT: Duration = Duration::from_secs(365 * 24 * 3600);

/// The limits Dart configures for one server.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq)]
pub struct Limits {
    /// Max bytes of a body that is not a multipart form.
    pub body: usize,
    /// Max bytes of a multipart form.
    pub multipart: usize,
    /// Max idle time between body bytes. Longer gets 408.
    pub body_timeout: Duration,
    /// Least average body bytes per second once `body_timeout` has passed;
    /// see [`Limits::body_due`]. 0 turns the check off.
    pub min_body_rate: u64,
    /// Deliver request heads and body chunks as they arrive.
    pub stream_request_bodies: bool,
    /// Keep-alive timeout, and the time a request head may take.
    pub idle_timeout: Duration,
    /// Most open connections; 0 is no limit.
    pub max_connections: usize,
}

impl Limits {
    /// Limits from the raw values Dart passes. Negative values become 0
    /// and timeouts are capped at [`MAX_TIMEOUT`].
    #[must_use]
    pub fn from_dart(
        max_body: i64,
        max_multipart: i64,
        body_timeout_ms: i64,
        min_body_rate: i64,
        max_connections: i64,
        idle_timeout_ms: i64,
    ) -> Self {
        Self {
            body: to_usize(max_body),
            multipart: to_usize(max_multipart),
            body_timeout: millis(body_timeout_ms),
            min_body_rate: u64::try_from(min_body_rate.max(0)).unwrap_or(0),
            stream_request_bodies: false,
            idle_timeout: millis(idle_timeout_ms),
            max_connections: to_usize(max_connections),
        }
    }

    /// When a body that began at `started`, last sent bytes at `last` and
    /// has sent `seen` bytes so far times out: after `body_timeout` without
    /// bytes, or once it falls below `min_body_rate`. Each byte buys
    /// `1 / min_body_rate` seconds after a first `body_timeout`, so a client
    /// that trickles a byte now and then cannot hold a request open.
    #[must_use]
    pub fn body_due(&self, started: Instant, last: Instant, seen: usize) -> Instant {
        let idle = last + self.body_timeout;
        if self.min_body_rate == 0 {
            return idle;
        }
        let seen = u64::try_from(seen).unwrap_or(u64::MAX);
        let earned = Duration::from_secs(seen / self.min_body_rate)
            + Duration::from_nanos(seen % self.min_body_rate * 1_000_000_000 / self.min_body_rate);
        let rate = started + (self.body_timeout + earned).min(MAX_TIMEOUT);
        idle.min(rate)
    }

    /// The body limit for a request.
    #[must_use]
    pub fn body_for(&self, multipart: bool) -> usize {
        if multipart { self.multipart } else { self.body }
    }

    /// Most request body bytes an HTTP/2 connection buffers across its
    /// streams: the largest body one request may send, and at least
    /// [`H2_BUFFER_MIN`]. One request of any allowed size always fits, but
    /// 128 streams cannot each hold a body at the limit.
    #[must_use]
    pub fn h2_buffer(&self) -> usize {
        self.body.max(self.multipart).max(H2_BUFFER_MIN)
    }
}

fn to_usize(value: i64) -> usize {
    usize::try_from(value.max(0)).unwrap_or(usize::MAX)
}

fn millis(value: i64) -> Duration {
    Duration::from_millis(u64::try_from(value.max(0)).unwrap_or(0)).min(MAX_TIMEOUT)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn an_h2_connection_buffers_the_largest_body_and_at_least_the_minimum() {
        let small = Limits::from_dart(10, 20, 0, 0, 0, 0);
        assert_eq!(small.h2_buffer(), H2_BUFFER_MIN);
        let big = Limits::from_dart(1 << 30, 5, 0, 0, 0, 0);
        assert_eq!(big.h2_buffer(), 1 << 30);
    }

    #[test]
    fn negative_values_become_zero_and_timeouts_are_capped() {
        let limits = Limits::from_dart(-1, 5, i64::MAX, -7, -3, 10);
        assert_eq!(limits.body, 0);
        assert_eq!(limits.multipart, 5);
        assert_eq!(limits.body_timeout, MAX_TIMEOUT);
        assert_eq!(limits.min_body_rate, 0);
        assert_eq!(limits.max_connections, 0);
        assert_eq!(limits.idle_timeout, Duration::from_millis(10));
    }

    #[test]
    fn a_body_times_out_when_idle_or_below_the_minimum_rate() {
        let limits = Limits::from_dart(10, 20, 10_000, 100, 0, 0);
        let start = Instant::now();
        let ten = Duration::from_secs(10);
        // Idle: ten seconds after the last bytes, however fast before.
        assert_eq!(
            limits.body_due(start, start + ten, 1 << 20),
            start + 2 * ten
        );
        // Slow: 250 bytes buy 2.5 s after the first ten.
        let last = start + Duration::from_secs(12);
        assert_eq!(
            limits.body_due(start, last, 250),
            start + Duration::from_millis(12_500)
        );
        let off = Limits::from_dart(10, 20, 10_000, 0, 0, 0);
        assert_eq!(off.body_due(start, last, 0), last + ten);
    }

    #[test]
    fn multipart_forms_get_their_own_limit() {
        let limits = Limits::from_dart(10, 20, 0, 0, 0, 0);
        assert_eq!(limits.body_for(false), 10);
        assert_eq!(limits.body_for(true), 20);
    }
}
