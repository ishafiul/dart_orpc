import 'dart:io';

/// The certificate and key of a server bound with
/// `RustHttpServer.bindSecure`.
///
/// Both are PEM. [certificateChain] holds the server's certificate first,
/// then any intermediates; [privateKey] is its key, as PKCS#8, PKCS#1 (RSA)
/// or SEC1 (EC). The server speaks TLS 1.2 and 1.3.
///
/// Unlike `dart:io`'s `SecurityContext`, which cannot be read back, these
/// are the bytes themselves, so Rust can use them.
final class RustHttpTls {
  /// TLS with the PEM [certificateChain] and [privateKey] bytes.
  const RustHttpTls({required this.certificateChain, required this.privateKey});

  /// TLS with the PEM files at [certificateChain] and [privateKey], such as
  /// `fullchain.pem` and `privkey.pem` from Let's Encrypt.
  static Future<RustHttpTls> fromFiles({
    required String certificateChain,
    required String privateKey,
  }) async => RustHttpTls(
    certificateChain: await File(certificateChain).readAsBytes(),
    privateKey: await File(privateKey).readAsBytes(),
  );

  /// The PEM certificate chain, leaf first.
  final List<int> certificateChain;

  /// The PEM private key.
  final List<int> privateKey;
}
