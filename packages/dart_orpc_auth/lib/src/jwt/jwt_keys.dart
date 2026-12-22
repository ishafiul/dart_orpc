import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dart_orpc_core/dart_orpc_core.dart';

import 'jwt_algorithm.dart';
import 'jwt_key.dart';

/// Finds the keys that may have signed a token, from its header.
///
/// [JwtKeySet] holds a fixed set; [RemoteJwks] fetches an identity
/// provider's JSON Web Key Set and follows its key rotation.
abstract interface class JwtKeyResolver {
  /// The keys for a token signed with [algorithm] that names [keyId] in its
  /// `kid` header, or has none. Keys for other algorithms are ignored.
  FutureOr<Iterable<JwtKey>> keysFor({
    required JwtAlgorithm algorithm,
    required String? keyId,
  });
}

/// A fixed set of keys.
///
/// A token with a `kid` is checked only against the key with that [JwtKey.id];
/// one without is checked against every key for its algorithm. To rotate, list
/// the new key next to the old one until the old one's tokens expire.
final class JwtKeySet implements JwtKeyResolver {
  JwtKeySet(Iterable<JwtKey> keys) : keys = List.unmodifiable(keys) {
    final ids = <String>{};
    for (final key in this.keys) {
      if (key.id case final id? when !ids.add(id)) {
        throw ArgumentError.value(id, 'keys', 'has two keys with this id');
      }
    }
  }

  /// The signature keys of a JSON Web Key Set, `{"keys": [...]}`.
  ///
  /// Keys this package can't use, such as encryption keys or unsupported key
  /// types, are skipped, as RFC 7517 asks. A key that names no `alg`, which is
  /// optional, is for `RS256` if it is an RSA key, and for the algorithm of its
  /// curve if it is an EC key. Keys may share a `kid`; a token that names it is
  /// checked against each. Throws a [FormatException] when [jwks] is not a key
  /// set.
  factory JwtKeySet.fromJwks(JsonObject jwks) {
    final entries = switch (jwks['keys']) {
      final List<Object?> keys => keys,
      _ => throw const FormatException('A JWKS needs a "keys" list.'),
    };
    return JwtKeySet._([
      for (final entry in entries)
        if (entry is JsonObject) ?_usableJwk(entry),
    ]);
  }

  JwtKeySet._(Iterable<JwtKey> keys) : keys = List.unmodifiable(keys);

  final List<JwtKey> keys;

  @override
  Iterable<JwtKey> keysFor({
    required JwtAlgorithm algorithm,
    required String? keyId,
  }) => keys.where(
    (key) => key.algorithm == algorithm && (keyId == null || key.id == keyId),
  );
}

JwtKey? _usableJwk(JsonObject jwk) {
  try {
    return JwtKey.fromJwk(jwk, algorithm: _defaultAlgorithm(jwk));
  } on ArgumentError {
    return null;
  }
}

/// The algorithm of a [jwk] that names none, or null when it is unclear.
JwtAlgorithm? _defaultAlgorithm(JsonObject jwk) =>
    switch ((jwk['kty'], jwk['crv'])) {
      ('RSA', _) => JwtAlgorithm.rs256,
      ('EC', 'P-256') => JwtAlgorithm.es256,
      ('EC', 'P-384') => JwtAlgorithm.es384,
      ('EC', 'P-521') => JwtAlgorithm.es512,
      _ => null,
    };

/// Reads a JSON Web Key Set document from [uri].
typedef JwksFetcher = Future<JsonObject> Function(Uri uri);

/// An identity provider's JSON Web Key Set, fetched from [uri] and cached.
///
/// Keys are refetched when the cache is older than [cacheFor], and when a
/// token names a `kid` the cache doesn't have, at most once per
/// [minRefreshInterval], so a provider's new key is picked up right away
/// while forged `kid`s can't flood it. When a refetch fails, the cached keys
/// stay in use; the error is thrown only when there are none, and then the
/// provider is asked at most once a second.
///
/// A fetch fails after [fetchTimeout], and when the set is over 1 MiB or an
/// `https` [uri] redirects to `http`.
final class RemoteJwks implements JwtKeyResolver {
  RemoteJwks(
    this.uri, {
    this.cacheFor = const Duration(minutes: 10),
    this.minRefreshInterval = const Duration(seconds: 30),
    this.fetchTimeout = const Duration(seconds: 10),
    JwksFetcher? fetch,
    DateTime Function()? clock,
  }) : _fetch = fetch ?? ((uri) => _fetchOverHttp(uri, fetchTimeout)),
       _clock = clock ?? DateTime.now;

  final Uri uri;
  final Duration cacheFor;
  final Duration minRefreshInterval;
  final Duration fetchTimeout;
  final JwksFetcher _fetch;
  final DateTime Function() _clock;

  JwtKeySet? _keys;
  DateTime? _fetchedAt;
  DateTime? _attemptedAt;
  Future<JwtKeySet>? _refreshing;

  /// Why there are no keys, after a first fetch that failed.
  (Object, StackTrace)? _failure;
  static const _retryDelay = Duration(seconds: 1);

  @override
  Future<Iterable<JwtKey>> keysFor({
    required JwtAlgorithm algorithm,
    required String? keyId,
  }) async {
    final keys = _keys;
    if (keys == null) {
      if (_failure case (final error, final stackTrace)
          when _refreshing == null &&
              _clock().difference(_attemptedAt!) < _retryDelay) {
        Error.throwWithStackTrace(error, stackTrace);
      }
      return (await _refresh()).keysFor(algorithm: algorithm, keyId: keyId);
    }
    final fetchedAt = _fetchedAt!;
    final stale = _clock().difference(fetchedAt) >= cacheFor;
    var matching = keys.keysFor(algorithm: algorithm, keyId: keyId);
    final unknownKey = matching.isEmpty && keyId != null;
    if ((stale || unknownKey) && _mayRetry) {
      matching = (await _refresh()).keysFor(algorithm: algorithm, keyId: keyId);
    }
    return matching;
  }

  bool get _mayRetry {
    final attemptedAt = _attemptedAt;
    return attemptedAt == null ||
        _clock().difference(attemptedAt) >= minRefreshInterval;
  }

  /// Fetches the keys once for every caller waiting at the same time.
  Future<JwtKeySet> _refresh() {
    if (_refreshing case final pending?) return pending;
    final refresh = _fetchKeys();
    _refreshing = refresh;
    refresh.whenComplete(() {
      if (identical(_refreshing, refresh)) _refreshing = null;
    }).ignore();
    return refresh;
  }

  Future<JwtKeySet> _fetchKeys() async {
    _attemptedAt = _clock();
    try {
      final keys = JwtKeySet.fromJwks(await _fetch(uri).timeout(fetchTimeout));
      _keys = keys;
      _fetchedAt = _clock();
      _failure = null;
      return keys;
    } on Object catch (error, stackTrace) {
      if (_keys case final cached?) return cached;
      _attemptedAt = _clock();
      _failure = (error, stackTrace);
      rethrow;
    }
  }
}

/// Far more than a key set needs.
const _maxJwksBytes = 1024 * 1024;

Future<JsonObject> _fetchOverHttp(Uri uri, Duration timeout) async {
  final client = HttpClient();
  try {
    // Closing the client below also stops a fetch that timed out.
    return await _readJwks(client, uri).timeout(timeout);
  } finally {
    client.close(force: true);
  }
}

Future<JsonObject> _readJwks(HttpClient client, Uri uri) async {
  final request = await client.getUrl(uri);
  request.headers.set(HttpHeaders.acceptHeader, 'application/json');
  final response = await request.close();
  if (uri.isScheme('https') &&
      response.redirects.any(
        (redirect) => redirect.location.isScheme('http'),
      )) {
    throw HttpException('The JWKS redirects to plain HTTP', uri: uri);
  }
  if (response.statusCode != HttpStatus.ok) {
    throw HttpException(
      'JWKS request answered ${response.statusCode}',
      uri: uri,
    );
  }
  final bytes = BytesBuilder(copy: false);
  await for (final chunk in response) {
    bytes.add(chunk);
    if (bytes.length > _maxJwksBytes) {
      throw HttpException('The JWKS is over $_maxJwksBytes bytes', uri: uri);
    }
  }
  return switch (jsonDecode(utf8.decode(bytes.takeBytes()))) {
    final JsonObject jwks => jwks,
    _ => throw FormatException('The JWKS at $uri is not a JSON object.'),
  };
}
