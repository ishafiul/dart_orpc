//! The TLS configuration of a server, from PEM certificates and a key.

use std::sync::Arc;

use rustls::ServerConfig;
use rustls::pki_types::pem::PemObject;
use rustls::pki_types::{CertificateDer, PrivateKeyDer};

/// Why a TLS configuration could not be made. The values are what Dart
/// receives (negative) from `rust_http_tls_config`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum TlsConfigError {
    /// No certificate, or one that is not valid PEM.
    Certificate = 1,
    /// No private key, or one that is not valid PEM.
    PrivateKey = 2,
    /// The key does not fit the certificate, or rustls refused them.
    Rejected = 3,
}

/// The protocols offered in ALPN, most preferred first.
const ALPN: &[&[u8]] = &[b"h2", b"http/1.1"];

/// A server configuration with the PEM certificate chain (leaf first) in
/// `certificate_pem` and the PEM private key (PKCS#8, PKCS#1 or SEC1) in
/// `key_pem`. TLS 1.2 and 1.3 with rustls's safe defaults.
///
/// # Errors
/// [`TlsConfigError`] when the PEM cannot be read or rustls refuses it.
pub fn server_config(
    certificate_pem: &[u8],
    key_pem: &[u8],
) -> Result<Arc<ServerConfig>, TlsConfigError> {
    let chain = CertificateDer::pem_slice_iter(certificate_pem)
        .collect::<Result<Vec<_>, _>>()
        .map_err(|_| TlsConfigError::Certificate)?;
    if chain.is_empty() {
        return Err(TlsConfigError::Certificate);
    }
    let key = PrivateKeyDer::from_pem_slice(key_pem).map_err(|_| TlsConfigError::PrivateKey)?;
    // ring, not aws-lc-rs: it is small and self-contained, so it builds
    // for the prebuilt targets (old glibc, static Windows CRT) like the rest
    // of this crate. It has no post-quantum key exchange, which is why
    // rustls deprecates it; another provider here is all a switch needs.
    #[allow(deprecated)]
    let provider = rustls::crypto::ring::default_provider();
    let mut config = ServerConfig::builder_with_provider(Arc::new(provider))
        .with_safe_default_protocol_versions()
        .map_err(|_| TlsConfigError::Rejected)?
        .with_no_client_auth()
        .with_single_cert(chain, key)
        .map_err(|_| TlsConfigError::Rejected)?;
    config.alpn_protocols = ALPN.iter().map(|protocol| protocol.to_vec()).collect();
    Ok(Arc::new(config))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn certified() -> rcgen::CertifiedKey<rcgen::KeyPair> {
        rcgen::generate_simple_self_signed(vec!["localhost".into()]).unwrap()
    }

    #[test]
    fn a_certificate_and_its_key_make_a_config_offering_h2_and_http1() {
        let certified = certified();

        let config = server_config(
            certified.cert.pem().as_bytes(),
            certified.signing_key.serialize_pem().as_bytes(),
        )
        .unwrap();

        assert_eq!(
            config.alpn_protocols,
            vec![b"h2".to_vec(), b"http/1.1".to_vec()]
        );
    }

    #[test]
    fn missing_or_broken_pem_is_reported() {
        let certified = certified();
        let key = certified.signing_key.serialize_pem();
        let certificate = certified.cert.pem();

        assert_eq!(
            server_config(b"", key.as_bytes()).unwrap_err(),
            TlsConfigError::Certificate
        );
        assert_eq!(
            server_config(b"not pem", key.as_bytes()).unwrap_err(),
            TlsConfigError::Certificate
        );
        assert_eq!(
            server_config(certificate.as_bytes(), b"").unwrap_err(),
            TlsConfigError::PrivateKey
        );
    }

    #[test]
    fn a_key_that_does_not_fit_the_certificate_is_rejected() {
        let certificate = certified().cert.pem();
        let other_key = certified().signing_key.serialize_pem();

        assert_eq!(
            server_config(certificate.as_bytes(), other_key.as_bytes()).unwrap_err(),
            TlsConfigError::Rejected
        );
    }
}
