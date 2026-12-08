//! A connection's byte stream: the socket itself, or TLS over it.
//!
//! The rest of the loop reads and writes plaintext through [`Link`] and
//! does not know whether TLS is on. TLS is `rustls`, a synchronous state
//! machine, so it runs on the loop's thread like the socket does.

use std::io::{self, ErrorKind, Read, Write};
use std::net::Shutdown;
use std::sync::Arc;

use rustls::{ServerConfig, ServerConnection};

use crate::stream::Stream;

/// Plaintext that TLS may hold before [`Link::write`] reports
/// `WouldBlock`, like a socket's send buffer, so backpressure still works.
const TLS_OUT_LIMIT: usize = 64 * 1024;

/// The socket of a connection, with TLS when the server has it.
#[derive(Debug)]
pub struct Link {
    /// The socket, for the poller and shutdown.
    pub socket: Stream,
    tls: Option<Box<ServerConnection>>,
    close_notified: bool,
}

impl Link {
    /// A connection without TLS.
    #[must_use]
    pub fn plain(socket: Stream) -> Self {
        Self {
            socket,
            tls: None,
            close_notified: false,
        }
    }

    /// A TLS connection with `config`. The handshake runs as the
    /// connection is read.
    ///
    /// # Errors
    /// When rustls cannot start a connection with `config`.
    pub fn tls(socket: Stream, config: &Arc<ServerConfig>) -> io::Result<Self> {
        let mut tls = ServerConnection::new(config.clone()).map_err(io::Error::other)?;
        tls.set_buffer_limit(Some(TLS_OUT_LIMIT));
        Ok(Self {
            socket,
            tls: Some(Box::new(tls)),
            close_notified: false,
        })
    }

    /// Whether the connection uses TLS.
    #[must_use]
    pub fn is_tls(&self) -> bool {
        self.tls.is_some()
    }

    /// Whether TLS negotiated HTTP/2 (ALPN `h2`).
    #[must_use]
    pub fn negotiated_h2(&self) -> bool {
        self.tls
            .as_ref()
            .is_some_and(|tls| tls.alpn_protocol() == Some(b"h2"))
    }

    /// Whether TLS records wait to be written to the socket.
    #[must_use]
    pub fn has_backlog(&self) -> bool {
        self.tls.as_ref().is_some_and(|tls| tls.wants_write())
    }

    /// Reads plaintext. `Ok(0)` is the end: the peer closed (with TLS, a
    /// `close_notify` or the socket's end). `WouldBlock` when the socket
    /// has no more bytes; TLS handshake replies are written on the way.
    ///
    /// # Errors
    /// Socket errors, `WouldBlock`, and `InvalidData` when TLS fails (the
    /// alert is sent first).
    pub fn read(&mut self, buf: &mut [u8]) -> io::Result<usize> {
        let Self { socket, tls, .. } = self;
        let Some(tls) = tls else {
            let mut socket = &*socket;
            return socket.read(buf);
        };
        loop {
            match tls.reader().read(buf) {
                Ok(read) => return Ok(read),
                Err(e) if e.kind() == ErrorKind::WouldBlock => {}
                Err(e) => return Err(e),
            }
            let mut from = &*socket;
            match tls.read_tls(&mut from) {
                Ok(0) => return Ok(0),
                Ok(_) => {}
                Err(e) => return Err(e),
            }
            let processed = tls.process_new_packets();
            // Handshake messages, or the alert of a failure.
            let sent = send(tls, socket);
            if let Err(error) = processed {
                return Err(io::Error::new(ErrorKind::InvalidData, error));
            }
            sent?;
        }
    }

    /// Writes plaintext; with TLS, it is encrypted and as much as the
    /// socket takes is sent. `WouldBlock` when nothing more fits.
    ///
    /// # Errors
    /// Socket errors and `WouldBlock`.
    pub fn write(&mut self, buf: &[u8]) -> io::Result<usize> {
        let Self { socket, tls, .. } = self;
        let Some(tls) = tls else {
            let mut socket = &*socket;
            return socket.write(buf);
        };
        send(tls, socket)?;
        let taken = tls.writer().write(buf)?;
        send(tls, socket)?;
        if taken == 0 && !buf.is_empty() {
            return Err(ErrorKind::WouldBlock.into());
        }
        Ok(taken)
    }

    /// Writes TLS records still waiting, as far as the socket takes them.
    ///
    /// # Errors
    /// Socket errors; a full socket is not one.
    pub fn send_backlog(&mut self) -> io::Result<()> {
        let Self { socket, tls, .. } = self;
        tls.as_mut().map_or(Ok(()), |tls| send(tls, socket))
    }

    /// Before the socket's write side shuts: with TLS, queues the
    /// `close_notify` alert once and tries to send it. Returns whether it
    /// was queued now, so the caller waits for it to go out.
    pub fn notify_close(&mut self) -> bool {
        if self.close_notified {
            return false;
        }
        let Some(tls) = self.tls.as_mut() else {
            return false;
        };
        self.close_notified = true;
        tls.send_close_notify();
        let _ = self.send_backlog();
        true
    }

    /// Reads raw socket bytes, which a closing connection drops unread.
    ///
    /// # Errors
    /// Socket errors and `WouldBlock`.
    pub fn read_raw(&self, buf: &mut [u8]) -> io::Result<usize> {
        let mut socket = &self.socket;
        socket.read(buf)
    }

    /// Shuts down the read, write or both halves of the socket.
    ///
    /// # Errors
    /// The OS error, if any.
    pub fn shutdown(&self, how: Shutdown) -> io::Result<()> {
        self.socket.shutdown(how)
    }
}

/// Writes `tls`'s waiting records to `socket` until it is full.
fn send(tls: &mut ServerConnection, socket: &Stream) -> io::Result<()> {
    while tls.wants_write() {
        let mut to = socket;
        match tls.write_tls(&mut to) {
            Ok(0) => return Err(ErrorKind::WriteZero.into()),
            Ok(_) => {}
            Err(e) if e.kind() == ErrorKind::WouldBlock => return Ok(()),
            Err(e) if e.kind() == ErrorKind::Interrupted => {}
            Err(e) => return Err(e),
        }
    }
    Ok(())
}
