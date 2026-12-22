import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:pointycastle/export.dart' as pc;

import 'credential_source.dart';

/// A guard that authenticates calls with an API key and binds the caller as
/// a typed principal [P] under [principalKey].
///
/// Extend it and look the key up; for a fixed set of keys, [ApiKeySet] does
/// the lookup in constant time:
///
/// ```dart
/// final class PartnerKeyGuard extends ApiKeyAuthGuard<Partner> {
///   PartnerKeyGuard(AppConfig config) : _keys = ApiKeySet(config.partnerKeys);
///
///   final ApiKeySet<Partner> _keys;
///
///   @override
///   RpcContextKey<Partner> get principalKey => partnerKey;
///
///   @override
///   Partner? principal(String apiKey, RpcContext context) => _keys[apiKey];
/// }
/// ```
///
/// A missing key, or one with no principal, fails the call with
/// `UNAUTHORIZED`. Pair it with `@ApiKeyAuth(guard: ...)` to document the
/// header in OpenAPI.
///
/// When a principal is already bound under [principalKey], the guard keeps
/// it and reads no key, as [JwtAuthGuard] does. See [acceptsBoundPrincipal].
///
/// To let anonymous calls through as well, see [requiresCredential].
abstract base class ApiKeyAuthGuard<P extends Object> implements RpcGuard {
  const ApiKeyAuthGuard();

  /// The key the principal is bound under, for later guards and handlers.
  RpcContextKey<P> get principalKey;

  /// Where the key is read from: the `x-api-key` header by default. Keep it
  /// in step with the `header` of `@ApiKeyAuth`.
  RpcCredentialSource get keySource =>
      const HeaderCredentialSource('x-api-key');

  /// The principal [apiKey] belongs to, or `null` to refuse the call.
  ///
  /// Store and compare hashes of keys, not the keys, as [ApiKeySet] does, so
  /// a leaked store or a timing side channel doesn't reveal them.
  FutureOr<P?> principal(String apiKey, RpcContext context);

  /// Whether a principal already bound under [principalKey] stands for the
  /// caller, so no key is read; `true` by default.
  ///
  /// Only server code binds values: app bindings, HTTP middleware, earlier
  /// guards and in-process callers. Return `false` to always require a key.
  bool get acceptsBoundPrincipal => true;

  /// Whether a call without a key is refused; `true` by default.
  ///
  /// Return `false` for a procedure that is public but does more for a known
  /// caller: a call without a key continues with no principal bound, and
  /// one with a rejected key still fails with `UNAUTHORIZED`. The handler
  /// reads the caller with `context.binding(principalKey)`, which is `null`
  /// for an anonymous call. Pair it with
  /// `@ApiKeyAuth(guard: ..., required: false)`.
  bool get requiresCredential => true;

  @override
  Future<void> canActivate(RpcGuardContext context) async {
    if (acceptsBoundPrincipal &&
        context.rpcContext.binding(principalKey) != null) {
      return;
    }
    final apiKey = keySource.read(context.rpcContext);
    if (apiKey == null) {
      // A bound principal that this guard doesn't accept must not pass as the
      // caller, so only a call with none is anonymous.
      if (!requiresCredential &&
          context.rpcContext.binding(principalKey) == null) {
        return;
      }
      throw RpcException.unauthorized('An API key is required.');
    }
    final principal = await this.principal(apiKey, context.rpcContext);
    if (principal == null) {
      throw RpcException.unauthorized('The API key is invalid.');
    }
    context.bind(principalKey, principal);
  }
}

/// A fixed set of API keys and the principal each belongs to.
///
/// Keys are kept only as SHA-256 hashes, and a lookup compares the hash of
/// the presented key with every stored hash in constant time, so its timing
/// doesn't depend on which key matched or how much of it.
final class ApiKeySet<P extends Object> {
  /// [keys] maps each API key to its principal. Keys must not be empty.
  ApiKeySet(Map<String, P> keys)
    : _entries = List.unmodifiable([
        for (final MapEntry(:key, :value) in keys.entries)
          (_checkedHash(key), value),
      ]);

  /// [hashes] maps the SHA-256 hash of each API key to its principal, so
  /// configuration never holds the keys themselves. See [hashApiKey].
  ApiKeySet.hashed(Map<List<int>, P> hashes)
    : _entries = List.unmodifiable([
        for (final MapEntry(:key, :value) in hashes.entries)
          if (key.length == 32)
            (Uint8List.fromList(key), value)
          else
            throw ArgumentError.value(key, 'hashes', 'needs SHA-256 hashes'),
      ]);

  final List<(Uint8List, P)> _entries;

  /// The principal [apiKey] belongs to, or `null`.
  P? operator [](String apiKey) {
    final hash = hashApiKey(apiKey);
    P? found;
    for (final (stored, principal) in _entries) {
      if (_equalInConstantTime(stored, hash)) found = principal;
    }
    return found;
  }
}

/// The SHA-256 hash of [apiKey], as [ApiKeySet.hashed] stores it.
Uint8List hashApiKey(String apiKey) =>
    pc.SHA256Digest().process(Uint8List.fromList(utf8.encode(apiKey)));

Uint8List _checkedHash(String apiKey) {
  if (apiKey.isEmpty) {
    throw ArgumentError.value(apiKey, 'keys', 'must not hold an empty key');
  }
  return hashApiKey(apiKey);
}

bool _equalInConstantTime(Uint8List left, Uint8List right) {
  if (left.length != right.length) return false;
  var difference = 0;
  for (var index = 0; index < left.length; index++) {
    difference |= left[index] ^ right[index];
  }
  return difference == 0;
}
