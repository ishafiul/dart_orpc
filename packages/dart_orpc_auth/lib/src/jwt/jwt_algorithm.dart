/// The kind of key a [JwtAlgorithm] verifies with.
enum JwtKeyType { hmac, rsa, ec }

/// A JWS signature algorithm a `JwtVerifier` accepts.
///
/// `none` and the algorithms not listed here are always rejected.
enum JwtAlgorithm {
  hs256('HS256', JwtKeyType.hmac),
  hs384('HS384', JwtKeyType.hmac),
  hs512('HS512', JwtKeyType.hmac),
  rs256('RS256', JwtKeyType.rsa),
  rs384('RS384', JwtKeyType.rsa),
  rs512('RS512', JwtKeyType.rsa),
  ps256('PS256', JwtKeyType.rsa),
  ps384('PS384', JwtKeyType.rsa),
  ps512('PS512', JwtKeyType.rsa),
  es256('ES256', JwtKeyType.ec),
  es384('ES384', JwtKeyType.ec),
  es512('ES512', JwtKeyType.ec);

  const JwtAlgorithm(this.jwaName, this.keyType);

  /// The `alg` header value, such as `RS256`.
  final String jwaName;

  final JwtKeyType keyType;

  /// The algorithm named [jwaName], or `null` when it is not supported.
  static JwtAlgorithm? tryParse(String jwaName) {
    for (final algorithm in values) {
      if (algorithm.jwaName == jwaName) return algorithm;
    }
    return null;
  }

  /// The smallest HMAC secret, in bytes, RFC 7518 allows: the hash size.
  int get minimumHmacSecretLength => switch (this) {
    hs256 => 32,
    hs384 => 48,
    hs512 => 64,
    _ => 0,
  };

  /// The curve an ECDSA algorithm signs with, as a JWK `crv`.
  String? get curve => switch (this) {
    es256 => 'P-256',
    es384 => 'P-384',
    es512 => 'P-521',
    _ => null,
  };

  /// The length of an ECDSA signature, `r` and `s` concatenated.
  int? get ecSignatureLength => switch (this) {
    es256 => 64,
    es384 => 96,
    es512 => 132,
    _ => null,
  };
}
