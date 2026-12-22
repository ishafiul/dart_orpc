import 'dart:convert';
import 'dart:typed_data';

import 'package:dart_orpc_core/dart_orpc_core.dart';

import 'base64url.dart';
import 'jwt_algorithm.dart';
import 'jwt_key.dart';
import 'jwt_keys.dart';

/// Why a [JwtVerifier] rejected a token.
enum JwtFailure {
  /// Not a JWS compact token, or a header or payload that isn't a JSON
  /// object.
  malformed,

  /// `alg` is missing, `none`, or not in [JwtVerifier.algorithms]; or the
  /// header has a `crit` extension.
  unsupportedAlgorithm,

  /// No key for the token's `kid` and algorithm.
  unknownKey,

  /// No key verifies the signature.
  invalidSignature,

  /// `exp` has passed, or is missing when required.
  expired,

  /// `nbf` is still ahead.
  notYetValid,

  /// `iss` is not one of [JwtVerifier.issuers].
  invalidIssuer,

  /// `aud` names none of [JwtVerifier.audiences].
  invalidAudience,

  /// A registered claim has the wrong JSON type, such as a string `exp`.
  invalidClaim,
}

/// A token a [JwtVerifier] rejected. [message] is for logs; never send it to
/// clients.
final class JwtVerificationException implements Exception {
  const JwtVerificationException(this.failure, this.message);

  final JwtFailure failure;
  final String message;

  @override
  String toString() => 'JwtVerificationException(${failure.name}): $message';
}

/// A token whose signature and claims a [JwtVerifier] checked.
final class VerifiedJwt {
  VerifiedJwt._({
    required this.token,
    required this.algorithm,
    required JsonObject header,
    required JsonObject claims,
  }) : header = Map.unmodifiable(header),
       claims = Map.unmodifiable(claims);

  /// The compact token as received.
  final String token;

  final JwtAlgorithm algorithm;
  final JsonObject header;

  /// Every claim of the payload, registered or not.
  final JsonObject claims;

  String? get keyId => header['kid'] as String?;
  String? get subject => claims['sub'] as String?;
  String? get issuer => claims['iss'] as String?;
  String? get id => claims['jti'] as String?;

  /// `aud` as a list, whether the token has one audience or several.
  List<String> get audience => switch (claims['aud']) {
    final String audience => [audience],
    final List<Object?> audiences => [
      for (final audience in audiences)
        if (audience case final String value) value,
    ],
    _ => const [],
  };

  DateTime? get expiresAt => _time(claims['exp']);
  DateTime? get notBefore => _time(claims['nbf']);
  DateTime? get issuedAt => _time(claims['iat']);

  /// The claim [name] when it is a [T], else `null`.
  T? claim<T extends Object>(String name) => switch (claims[name]) {
    final T value => value,
    _ => null,
  };
}

DateTime? _time(Object? seconds) => switch (seconds) {
  final num value when value.isFinite && value.abs() <= 8.64e12 =>
    DateTime.fromMillisecondsSinceEpoch((value * 1000).round(), isUtc: true),
  _ => null,
};

/// Verifies JSON Web Tokens (RFC 7519) signed with JWS compact
/// serialization: the signature with a key from [keys], then the `exp`,
/// `nbf`, `iss` and `aud` claims.
///
/// ```dart
/// final verifier = JwtVerifier(
///   keys: RemoteJwks(Uri.parse('https://issuer.example/.well-known/jwks.json')),
///   issuers: {'https://issuer.example/'},
///   audiences: {'shop-api'},
/// );
/// ```
final class JwtVerifier {
  JwtVerifier({
    required this.keys,
    Set<JwtAlgorithm>? algorithms,
    Set<String> issuers = const {},
    Set<String> audiences = const {},
    this.leeway = const Duration(seconds: 30),
    this.requireExpiration = true,
    this.maxTokenLength = 8192,
    DateTime Function()? clock,
  }) : algorithms = Set.unmodifiable(algorithms ?? JwtAlgorithm.values),
       issuers = Set.unmodifiable(issuers),
       audiences = Set.unmodifiable(audiences),
       _clock = clock ?? DateTime.now {
    if (this.algorithms.isEmpty) {
      throw ArgumentError.value(algorithms, 'algorithms', 'must not be empty');
    }
    if (leeway.isNegative) {
      throw ArgumentError.value(leeway, 'leeway', 'must not be negative');
    }
  }

  /// A verifier for tokens signed with one HMAC [secret], as an app that
  /// issues its own tokens uses.
  factory JwtVerifier.hmac(
    List<int> secret, {
    JwtAlgorithm algorithm = JwtAlgorithm.hs256,
    Set<String> issuers = const {},
    Set<String> audiences = const {},
    Duration leeway = const Duration(seconds: 30),
    DateTime Function()? clock,
  }) => JwtVerifier(
    keys: JwtKeySet([JwtKey.hmac(secret, algorithm: algorithm)]),
    algorithms: {algorithm},
    issuers: issuers,
    audiences: audiences,
    leeway: leeway,
    clock: clock,
  );

  final JwtKeyResolver keys;

  /// The algorithms accepted in the `alg` header; all supported ones by
  /// default. Each key still verifies only its own algorithm.
  final Set<JwtAlgorithm> algorithms;

  /// The accepted `iss` values; empty to accept any issuer.
  final Set<String> issuers;

  /// The accepted `aud` values; empty to accept any audience. A token is
  /// accepted when its audience names at least one of them.
  final Set<String> audiences;

  /// The clock skew allowed when checking `exp` and `nbf`.
  final Duration leeway;

  /// Whether a token without `exp` is rejected. Tokens that never expire
  /// can't be revoked, so this is on by default.
  final bool requireExpiration;

  /// The longest token accepted, in characters.
  final int maxTokenLength;

  final DateTime Function() _clock;

  /// [token]'s header and claims, once its signature and claims check out.
  ///
  /// Throws a [JwtVerificationException] saying why it doesn't.
  Future<VerifiedJwt> verify(String token) async {
    if (token.length > maxTokenLength) {
      _fail(JwtFailure.malformed, 'The token is longer than $maxTokenLength.');
    }
    final parts = token.split('.');
    if (parts.length != 3) {
      _fail(JwtFailure.malformed, 'The token does not have three parts.');
    }
    final header = _jsonPart(parts[0], 'header');
    final claims = _jsonPart(parts[1], 'payload');
    final signature = decodeBase64Url(parts[2]);
    if (signature == null) {
      _fail(JwtFailure.malformed, 'The signature is not base64url.');
    }

    final algorithm = switch (header['alg']) {
      final String name => JwtAlgorithm.tryParse(name),
      _ => null,
    };
    if (algorithm == null || !algorithms.contains(algorithm)) {
      _fail(
        JwtFailure.unsupportedAlgorithm,
        'The algorithm ${header['alg']} is not accepted.',
      );
    }
    if (header.containsKey('crit')) {
      _fail(
        JwtFailure.unsupportedAlgorithm,
        'The token has critical header extensions.',
      );
    }
    final keyId = switch (header['kid']) {
      null => null,
      final String kid => kid,
      _ => _fail(JwtFailure.malformed, 'The kid header is not a string.'),
    };

    final candidates = (await keys.keysFor(
      algorithm: algorithm,
      keyId: keyId,
    )).where((key) => key.algorithm == algorithm).toList();
    if (candidates.isEmpty) {
      _fail(
        JwtFailure.unknownKey,
        'No ${algorithm.jwaName} key${keyId == null ? '' : ' "$keyId"'}.',
      );
    }
    final signingInput = Uint8List.fromList(
      ascii.encode('${parts[0]}.${parts[1]}'),
    );
    if (!candidates.any((key) => key.verify(signingInput, signature))) {
      _fail(JwtFailure.invalidSignature, 'The signature does not verify.');
    }

    _checkClaims(claims);
    return VerifiedJwt._(
      token: token,
      algorithm: algorithm,
      header: header,
      claims: claims,
    );
  }

  void _checkClaims(JsonObject claims) {
    final now = _clock().toUtc();
    final expiresAt = _numericDate(claims, 'exp');
    if (expiresAt == null) {
      if (requireExpiration) {
        _fail(JwtFailure.expired, 'The token has no exp claim.');
      }
    } else if (now.difference(expiresAt) >= leeway) {
      // Not `expiresAt.add(leeway)`, which can lie beyond the last DateTime.
      _fail(JwtFailure.expired, 'The token expired at $expiresAt.');
    }
    final notBefore = _numericDate(claims, 'nbf');
    if (notBefore != null && now.add(leeway).isBefore(notBefore)) {
      _fail(JwtFailure.notYetValid, 'The token is valid from $notBefore.');
    }
    _numericDate(claims, 'iat');

    final issuer = claims['iss'];
    if (issuer != null && issuer is! String) {
      _fail(JwtFailure.invalidClaim, 'The iss claim is not a string.');
    }
    if (issuers.isNotEmpty && !issuers.contains(issuer)) {
      _fail(JwtFailure.invalidIssuer, 'The issuer $issuer is not accepted.');
    }

    final audience = switch (claims['aud']) {
      null => const <String>[],
      final String value => [value],
      final List<Object?> values
          when values.every((value) => value is String) =>
        values.cast<String>(),
      _ => _fail(
        JwtFailure.invalidClaim,
        'The aud claim is not a string or a list of strings.',
      ),
    };
    if (audiences.isNotEmpty && !audience.any(audiences.contains)) {
      _fail(
        JwtFailure.invalidAudience,
        'The audience $audience names none of $audiences.',
      );
    }
    for (final name in const ['sub', 'jti']) {
      if (claims[name] case final Object value when value is! String) {
        _fail(JwtFailure.invalidClaim, 'The $name claim is not a string.');
      }
    }
  }
}

JsonObject _jsonPart(String part, String name) {
  final bytes = decodeBase64Url(part);
  if (bytes == null) _fail(JwtFailure.malformed, 'The $name is not base64url.');
  try {
    if (jsonDecode(utf8.decode(bytes)) case final JsonObject object) {
      return object;
    }
  } on FormatException {
    // Reported below.
  }
  _fail(JwtFailure.malformed, 'The $name is not a JSON object.');
}

DateTime? _numericDate(JsonObject claims, String name) {
  final value = claims[name];
  if (value == null) return null;
  // DateTime holds ±8.64e15 ms; anything beyond is not a real date.
  if (value is! num || !value.isFinite || value.abs() > 8.64e12) {
    _fail(JwtFailure.invalidClaim, 'The $name claim is not a NumericDate.');
  }
  return _time(value);
}

Never _fail(JwtFailure failure, String message) =>
    throw JwtVerificationException(failure, message);
