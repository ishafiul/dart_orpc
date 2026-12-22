//! Accepting connections, and the listening socket.

use std::io::ErrorKind;
#[cfg(windows)]
use std::sync::Arc;

use mio::net::TcpListener;
use mio::{Interest, Poll, Token};

use super::{EventLoop, LISTENER};
use crate::connection::Connection;
use crate::limits::ACCEPT_RETRY;
use crate::link::Link;
use crate::listener::{self, ListenerSource, peer_bytes};
use crate::protocol::request_record::Peer;
use crate::stream::Stream;

impl EventLoop {
    pub(super) fn accept_all(&mut self) {
        self.accept_pending = false;
        let mut accepted = 0;
        loop {
            let Some(listener) = &self.listener else {
                return;
            };
            if accepted == self.max_accepts_per_turn {
                // More may wait: accept them on the next turn, after the
                // requests of this one.
                self.accept_pending = true;
                return;
            }
            if self.limits.max_connections > 0
                && self.connections.len() + self.http2.len() >= self.limits.max_connections
            {
                self.accept_retry_at = Some(self.now + ACCEPT_RETRY);
                return;
            }
            match listener.accept() {
                Ok((mut socket, peer)) => {
                    let _ = socket.set_nodelay(true);
                    let entry = self.connections.vacant_entry();
                    let index = entry.key();
                    if self
                        .poll
                        .registry()
                        .register(
                            &mut socket,
                            Token(index + 1),
                            Interest::READABLE | Interest::WRITABLE,
                        )
                        .is_err()
                    {
                        continue;
                    }
                    let link = match &self.tls {
                        None => Link::plain(socket),
                        Some(config) => match Link::tls(socket, config) {
                            Ok(link) => link,
                            Err(_) => continue,
                        },
                    };
                    let mut connection = Connection::new(link, peer, self.now);
                    // The request is often there already.
                    connection.queued = true;
                    entry.insert(connection);
                    accepted += 1;
                    self.ready.push_back(index);
                    self.arm_timer(index);
                }
                Err(e) if e.kind() == ErrorKind::WouldBlock => return,
                Err(e) if e.kind() == ErrorKind::Interrupted => {}
                Err(_) => {
                    // E.g. too many open files: retry soon, do not spin.
                    self.accept_retry_at = Some(self.now + ACCEPT_RETRY);
                    return;
                }
            }
        }
    }

    pub(super) fn close_listener(&mut self) {
        match self.listener.take() {
            Some(Acceptor::Watched(mut listener)) => {
                let _ = self.poll.registry().deregister(&mut listener);
            }
            #[cfg(unix)]
            Some(Acceptor::WatchedUnix(mut listener)) => {
                let _ = self.poll.registry().deregister(&mut listener);
            }
            _ => {}
        }
        self.accept_pending = false;
        self.accept_retry_at = None;
        if !self.released {
            self.released = true;
            listener::release_endpoint(&self.endpoint);
        }
    }
}

/// Where a loop accepts connections from.
pub(super) enum Acceptor {
    /// A socket watched by the loop's poller.
    Watched(TcpListener),
    /// A Unix domain socket watched by the loop's poller.
    #[cfg(unix)]
    WatchedUnix(mio::net::UnixListener),
    /// A socket shared with other loops, accepted from directly.
    #[cfg(windows)]
    Polled(Arc<std::net::TcpListener>),
}

impl Acceptor {
    pub(super) fn new(source: ListenerSource, poll: &Poll) -> std::io::Result<Self> {
        match source {
            ListenerSource::Owned(listener) => {
                let mut listener = TcpListener::from_std(listener);
                poll.registry()
                    .register(&mut listener, LISTENER, Interest::READABLE)?;
                Ok(Self::Watched(listener))
            }
            #[cfg(unix)]
            ListenerSource::Unix(listener) => {
                let mut listener = mio::net::UnixListener::from_std(listener);
                poll.registry()
                    .register(&mut listener, LISTENER, Interest::READABLE)?;
                Ok(Self::WatchedUnix(listener))
            }
            #[cfg(windows)]
            ListenerSource::Shared(listener) => Ok(Self::Polled(listener)),
        }
    }

    /// Whether accepts must be polled, as no event announces them.
    pub(super) fn is_polled(&self) -> bool {
        match self {
            Self::Watched(_) => false,
            #[cfg(unix)]
            Self::WatchedUnix(_) => false,
            #[cfg(windows)]
            Self::Polled(_) => true,
        }
    }

    /// A new connection and its peer; a Unix domain socket peer has no
    /// address, so it is all zeros, which Dart reports like dart:io.
    pub(super) fn accept(&self) -> std::io::Result<(Stream, Peer)> {
        match self {
            Self::Watched(listener) => {
                let (stream, address) = listener.accept()?;
                Ok((stream.into(), peer_bytes(address)))
            }
            #[cfg(unix)]
            Self::WatchedUnix(listener) => {
                let (stream, _) = listener.accept()?;
                Ok((stream.into(), [0; 18]))
            }
            #[cfg(windows)]
            Self::Polled(listener) => {
                let (stream, address) = listener.accept()?;
                stream.set_nonblocking(true)?;
                Ok((
                    mio::net::TcpStream::from_std(stream).into(),
                    peer_bytes(address),
                ))
            }
        }
    }
}
