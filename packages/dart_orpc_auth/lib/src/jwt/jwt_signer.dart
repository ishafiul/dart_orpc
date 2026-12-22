import 'dart:convert';
import 'dart:typed_data';

import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart' as jose;
import 'package:dart_orpc_core/dart_orpc_core.dart';

import 'base64url.dart';
import 'jwt_algorithm.dart';
import 'jwt_key.dart';
import 'jwt_verifier.dart';

const _registeredClaims = {'iss', 'sub', 'aud', 'exp', 'nbf', 'iat', 'jti'};

/// Issues JSON Web Tokens for a [JwtVerifier] with the same secret, as an
/// app with its own login does.
///
/// ```dart
/// final signer = JwtSigner.hmac(
///   utf8.encode(config.jwtSecret),
///   issuer: 'https://shop.example/',
///   lifetime: const Duration(minutes: 15),
/// );
/// final token = signer.sign(subject: user.id, claims: {'role': user.role});
/// ```
///
/// Every token expires: a signed token can't be revoked, so keep [lifetime]
/// short.
final class JwtSigner {
  /// A signer with one HMAC [secret], the pair of [JwtVerifier.hmac].
  ///
  /// [keyId] becomes the token's `kid`, for a verifier that holds several
  /// keys while they rotate. Throws an [ArgumentError] when [secret] is
  /// shorter than the hash, as [JwtKey.hmac] does, or [lifetime] is under a
  /// second.
  factory JwtSigner.hmac(
    List<int> secret, {
    JwtAlgorithm algorithm = JwtAlgorithm.hs256,
    String? keyId,
    String? issuer,
    Set<String> audiences = const {},
    Duration lifetime = const Duration(hours: 1),
    DateTime Function()? clock,
  }) {
    // Checks the algorithm and the length of the secret.
    JwtKey.hmac(secret, algorithm: algorithm);
    return JwtSigner._(
      jose.SecretKey(base64.encode(secret), isBase64Encoded: true),
      algorithm: algorithm,
      keyId: keyId,
      issuer: issuer,
      audiences: Set.unmodifiable(audiences),
      lifetime: _checkedLifetime(lifetime),
      clock: clock ?? DateTime.now,
    );
  }

  JwtSigner._(
    this._key, {
    required this.algorithm,
    required this.keyId,
    required this.issuer,
    required this.audiences,
    required this.lifetime,
    required DateTime Function() clock,
  }) : _clock = clock;

  final jose.SecretKey _key;
  final JwtAlgorithm algorithm;

  /// The `kid` header of each token, or `null` for none.
  final String? keyId;

  /// The `iss` claim of each token, or `null` for none.
  final String? issuer;

  /// The `aud` claim of each token; empty for none.
  final Set<String> audiences;

  /// How long a token is valid, unless [sign] is given another lifetime.
  final Duration lifetime;

  final DateTime Function() _clock;

  /// A compact token for [subject], issued now and expiring after [lifetime].
  ///
  /// [id] is the `jti` claim and [notBefore] the `nbf` claim. [claims] are
  /// the app's own and must be JSON; the client can read them, so keep
  /// secrets out. Throws an [ArgumentError] when [claims] names a registered
  /// claim, such as `exp`, which only the other parameters set.
  String sign({
    String? subject,
    String? id,
    DateTime? notBefore,
    Duration? lifetime,
    JsonObject claims = const {},
  }) {
    for (final name in claims.keys) {
      if (_registeredClaims.contains(name)) {
        throw ArgumentError.value(
          name,
          'claims',
          'is a registered claim that the signer sets',
        );
      }
    }
    final validFor = lifetime == null
        ? this.lifetime
        : _checkedLifetime(lifetime);
    final issuedAt = _seconds(_clock());
    final header = _encodePart({
      'alg': algorithm.jwaName,
      'typ': 'JWT',
      'kid': ?keyId,
    });
    final payload = _encodePart({
      ...claims,
      'iss': ?issuer,
      'sub': ?subject,
      if (audiences.isNotEmpty)
        'aud': audiences.length == 1 ? audiences.single : audiences.toList(),
      'iat': issuedAt,
      'nbf': ?(notBefore == null ? null : _seconds(notBefore)),
      'exp': issuedAt + validFor.inSeconds,
      'jti': ?id,
    });
    final signature = _implementation(algorithm)
        .sign(_key, Uint8List.fromList(ascii.encode('$header.$payload')));
    return '$header.$payload.${encodeBase64Url(signature)}';
  }

  @override
  String toString() =>
      'JwtSigner(${algorithm.jwaName}${keyId == null ? '' : ', $keyId'})';
}

String _encodePart(JsonObject json) =>
    encodeBase64Url(utf8.encode(jsonEncode(json)));

int _seconds(DateTime time) => time.millisecondsSinceEpoch ~/ 1000;

/// NumericDate claims hold whole seconds here, so a shorter lifetime would
/// expire at once.
Duration _checkedLifetime(Duration lifetime) {
  if (lifetime < const Duration(seconds: 1)) {
    throw ArgumentError.value(
      lifetime,
      'lifetime',
      'must be at least a second',
    );
  }
  return lifetime;
}

jose.JWTAlgorithm _implementation(JwtAlgorithm algorithm) =>
    switch (algorithm) {
      JwtAlgorithm.hs384 => jose.JWTAlgorithm.HS384,
      JwtAlgorithm.hs512 => jose.JWTAlgorithm.HS512,
      _ => jose.JWTAlgorithm.HS256,
    };
