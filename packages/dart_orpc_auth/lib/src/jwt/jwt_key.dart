import 'dart:convert';
import 'dart:typed_data';

import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart' as jose;
import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:pointycastle/export.dart' as pc;

import 'base64url.dart';
import 'jwt_algorithm.dart';

/// The smallest RSA modulus accepted, in bits.
const _minimumRsaBits = 2048;

/// A key that verifies JWT signatures made with one [algorithm].
///
/// Tying each key to one algorithm stops algorithm confusion: a token whose
/// `alg` header names another algorithm is never checked against it. [id]
/// is the `kid` that selects it when keys rotate.
final class JwtKey {
  JwtKey._(this.algorithm, this.id, this._key);

  /// A shared HMAC secret, for `HS256`, `HS384` or `HS512`.
  ///
  /// Throws an [ArgumentError] when [secret] is shorter than the hash, as
  /// RFC 7518 requires: 32 bytes for `HS256`.
  factory JwtKey.hmac(
    List<int> secret, {
    JwtAlgorithm algorithm = JwtAlgorithm.hs256,
    String? id,
  }) {
    _requireType(algorithm, JwtKeyType.hmac);
    if (secret.length < algorithm.minimumHmacSecretLength) {
      throw ArgumentError.value(
        '${secret.length} bytes',
        'secret',
        '${algorithm.jwaName} needs a secret of at least '
            '${algorithm.minimumHmacSecretLength} bytes',
      );
    }
    final bytes = Uint8List.fromList(secret);
    return JwtKey._(
      algorithm,
      id,
      jose.SecretKey(base64.encode(bytes), isBase64Encoded: true),
    );
  }

  /// [secret]'s UTF-8 bytes as an HMAC secret; see [JwtKey.hmac].
  factory JwtKey.hmacText(
    String secret, {
    JwtAlgorithm algorithm = JwtAlgorithm.hs256,
    String? id,
  }) => JwtKey.hmac(utf8.encode(secret), algorithm: algorithm, id: id);

  /// An RSA public key in PEM: a `PUBLIC KEY`, `RSA PUBLIC KEY` or
  /// `CERTIFICATE`, for `RS*` or `PS*`.
  ///
  /// Throws an [ArgumentError] for an unreadable key or one under 2048 bits.
  factory JwtKey.rsaPem(
    String pem, {
    JwtAlgorithm algorithm = JwtAlgorithm.rs256,
    String? id,
  }) {
    _requireType(algorithm, JwtKeyType.rsa);
    final key = _parsePem(
      pem,
      'RSA',
      (text) => text.contains('CERTIFICATE')
          ? jose.RSAPublicKey.cert(text)
          : jose.RSAPublicKey(text),
    );
    return JwtKey._(algorithm, id, _checkedRsa(key.key));
  }

  /// An EC public key in PEM: a `PUBLIC KEY` or `CERTIFICATE`, for `ES*`.
  ///
  /// Throws an [ArgumentError] for an unreadable key or one on another curve
  /// than [algorithm] signs with.
  factory JwtKey.ecPem(
    String pem, {
    JwtAlgorithm algorithm = JwtAlgorithm.es256,
    String? id,
  }) {
    _requireType(algorithm, JwtKeyType.ec);
    final key = _parsePem(
      pem,
      'EC',
      (text) => text.contains('CERTIFICATE')
          ? jose.ECPublicKey.cert(text)
          : jose.ECPublicKey(text),
    );
    final curve = _curveOf(key.key.parameters?.domainName);
    if (curve != algorithm.curve) {
      throw ArgumentError.value(
        curve ?? 'an unknown curve',
        'pem',
        '${algorithm.jwaName} needs a ${algorithm.curve} key',
      );
    }
    return JwtKey._(algorithm, id, key);
  }

  /// A public JSON Web Key (RFC 7517): `RSA` (`n`, `e`), `EC` (`crv`, `x`,
  /// `y`) or `oct` (`k`).
  ///
  /// The algorithm is the key's `alg`, or [algorithm] when it has none; the
  /// id is its `kid`. Throws an [ArgumentError] for a malformed key, one
  /// that is not for signatures (`use` other than `sig`), or one whose
  /// algorithm is missing, unsupported or doesn't fit the key. The error holds
  /// no key material.
  factory JwtKey.fromJwk(JsonObject jwk, {JwtAlgorithm? algorithm}) {
    String member(String name) => switch (jwk[name]) {
      final String value when value.isNotEmpty => value,
      _ => throw ArgumentError.value('<jwk>', 'jwk', 'needs a "$name" string'),
    };

    if (jwk['use'] case final Object use when use != 'sig') {
      throw ArgumentError.value('<jwk>', 'jwk', 'is not a signature key');
    }
    final resolved = switch (jwk['alg']) {
      null => algorithm,
      final String name => JwtAlgorithm.tryParse(name),
      _ => null,
    };
    if (resolved == null) {
      throw ArgumentError.value(
        jwk['alg'],
        'jwk',
        'needs a supported "alg", or an algorithm argument',
      );
    }
    final id = switch (jwk['kid']) {
      null => null,
      final String kid => kid,
      _ => throw ArgumentError.value('<jwk>', 'jwk', '"kid" must be a string'),
    };
    final kty = member('kty');
    final expectedKty = switch (resolved.keyType) {
      JwtKeyType.hmac => 'oct',
      JwtKeyType.rsa => 'RSA',
      JwtKeyType.ec => 'EC',
    };
    if (kty != expectedKty) {
      throw ArgumentError.value(
        kty,
        'jwk',
        '${resolved.jwaName} needs a "$expectedKty" key',
      );
    }
    switch (resolved.keyType) {
      case JwtKeyType.hmac:
        return JwtKey.hmac(
          _base64UrlBytes(member('k'), 'k'),
          algorithm: resolved,
          id: id,
        );
      case JwtKeyType.rsa:
        final key = pc.RSAPublicKey(
          _unsigned(_base64UrlBytes(member('n'), 'n')),
          _unsigned(_base64UrlBytes(member('e'), 'e')),
        );
        return JwtKey._(resolved, id, _checkedRsa(key));
      case JwtKeyType.ec:
        final crv = member('crv');
        if (crv != resolved.curve) {
          throw ArgumentError.value(
            crv,
            'jwk',
            '${resolved.jwaName} needs a ${resolved.curve} key',
          );
        }
        final domain = switch (resolved) {
          JwtAlgorithm.es384 => pc.ECCurve_secp384r1(),
          JwtAlgorithm.es512 => pc.ECCurve_secp521r1(),
          _ => pc.ECCurve_secp256r1(),
        };
        final pc.ECPoint? point;
        try {
          point = domain.curve.createPoint(
            _unsigned(_base64UrlBytes(member('x'), 'x')),
            _unsigned(_base64UrlBytes(member('y'), 'y')),
          );
        } on Object {
          throw ArgumentError.value('<jwk>', 'jwk', 'is not a point on $crv');
        }
        if (!_isOnCurve(point, domain.curve)) {
          throw ArgumentError.value('<jwk>', 'jwk', 'is not a point on $crv');
        }
        return JwtKey._(
          resolved,
          id,
          jose.ECPublicKey.raw(pc.ECPublicKey(point, domain)),
        );
    }
  }

  /// The only algorithm this key verifies.
  final JwtAlgorithm algorithm;

  /// The `kid` that selects this key, or `null`.
  final String? id;

  final jose.JWTKey _key;

  /// Whether [signature] is this key's signature of [signingInput], the
  /// token's `header.payload`.
  bool verify(Uint8List signingInput, Uint8List signature) {
    if (algorithm.ecSignatureLength case final length?
        when signature.length != length) {
      return false;
    }
    try {
      return _implementation(algorithm).verify(_key, signingInput, signature);
    } on Object {
      return false;
    }
  }

  @override
  String toString() =>
      'JwtKey(${algorithm.jwaName}${id == null ? '' : ', $id'})';
}

jose.JWTAlgorithm _implementation(JwtAlgorithm algorithm) =>
    switch (algorithm) {
      JwtAlgorithm.hs256 => jose.JWTAlgorithm.HS256,
      JwtAlgorithm.hs384 => jose.JWTAlgorithm.HS384,
      JwtAlgorithm.hs512 => jose.JWTAlgorithm.HS512,
      JwtAlgorithm.rs256 => jose.JWTAlgorithm.RS256,
      JwtAlgorithm.rs384 => jose.JWTAlgorithm.RS384,
      JwtAlgorithm.rs512 => jose.JWTAlgorithm.RS512,
      JwtAlgorithm.ps256 => jose.JWTAlgorithm.PS256,
      JwtAlgorithm.ps384 => jose.JWTAlgorithm.PS384,
      JwtAlgorithm.ps512 => jose.JWTAlgorithm.PS512,
      JwtAlgorithm.es256 => jose.JWTAlgorithm.ES256,
      JwtAlgorithm.es384 => jose.JWTAlgorithm.ES384,
      JwtAlgorithm.es512 => jose.JWTAlgorithm.ES512,
    };

void _requireType(JwtAlgorithm algorithm, JwtKeyType type) {
  if (algorithm.keyType != type) {
    throw ArgumentError.value(
      algorithm.jwaName,
      'algorithm',
      'is not an ${type.name.toUpperCase()} algorithm',
    );
  }
}

T _parsePem<T>(String pem, String kind, T Function(String pem) parse) {
  try {
    return parse(pem.trim());
  } on Object {
    throw ArgumentError.value(
      '<pem>',
      'pem',
      'is not a readable $kind public key',
    );
  }
}

jose.RSAPublicKey _checkedRsa(pc.RSAPublicKey key) {
  final bits = key.modulus?.bitLength ?? 0;
  if (bits < _minimumRsaBits) {
    throw ArgumentError.value(
      '$bits bits',
      'key',
      'RSA keys need at least $_minimumRsaBits bits',
    );
  }
  return jose.RSAPublicKey.raw(key);
}

String? _curveOf(String? domainName) => switch (domainName) {
  'prime256v1' || 'secp256r1' => 'P-256',
  'secp384r1' => 'P-384',
  'secp521r1' => 'P-521',
  _ => null,
};

/// [value] decoded as unpadded base64url, or an [ArgumentError] naming
/// [member]. The value stays out of the error: `k` is the secret itself.
Uint8List _base64UrlBytes(String value, String member) =>
    decodeBase64Url(value) ??
    (throw ArgumentError.value('<jwk>', 'jwk', '"$member" is not base64url'));

/// Whether [point] satisfies y² = x³ + ax + b, so a crafted JWK can't
/// smuggle in a point off the curve (an invalid-curve attack).
bool _isOnCurve(pc.ECPoint point, pc.ECCurve curve) {
  final x = point.x;
  final y = point.y;
  final a = curve.a;
  final b = curve.b;
  if (x == null || y == null || a == null || b == null) return false;
  return y * y == x * x * x + a * x + b;
}

BigInt _unsigned(List<int> bytes) {
  var result = BigInt.zero;
  for (final byte in bytes) {
    result = (result << 8) | BigInt.from(byte);
  }
  return result;
}
