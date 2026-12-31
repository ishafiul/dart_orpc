import 'dart:async';

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';

import 'policy_metadata.dart';

/// The procedure metadata key [RateLimit] is recorded under.
const rateLimitMetadataKey = 'rateLimit';

const _maxCallsField = 'maxCalls';
const _windowSecondsField = 'windowSeconds';

/// Limits how often one caller may call a procedure, checked by a
/// [RateLimitGuard].
///
/// ```dart
/// @UseGuards([RateLimitGuard])
/// @RateLimit(maxCalls: 5, windowSeconds: 60)
/// @RpcMethod(name: 'login')
/// Future<SessionDto> login(RpcContext context, @RpcInput() LoginDto input)
/// ```
///
/// On a controller it applies to each of its procedures, every one with a
/// count of its own. When several apply, a call must fit all of them. The
/// declaration is recorded as procedure metadata, so it limits nothing
/// without a [RateLimitGuard] on the procedure.
@RpcMetadata(rateLimitMetadataKey)
final class RateLimit {
  const RateLimit({required this.maxCalls, this.windowSeconds = 60})
    : assert(maxCalls > 0, 'maxCalls must be positive.'),
      assert(windowSeconds > 0, 'windowSeconds must be positive.');

  /// The calls one caller may make in any [windowSeconds].
  final int maxCalls;
  final int windowSeconds;
}

/// A guard that enforces the [RateLimit] declarations of a procedure.
///
/// Guards run for every call, so a limit holds over RPC, REST, SSE and
/// WebSocket together, and each call of a batch counts. A refused call is
/// `RESOURCE_EXHAUSTED` with `retryAfterSeconds` in its details, and a
/// `Retry-After` header over HTTP.
///
/// Calls count in this isolate unless the module binds a [RateLimitStore].
/// When the store fails, the call fails.
///
/// Callers are told apart by address. Extend the guard to count by user, and
/// list it after the authentication guard:
///
/// ```dart
/// final class UserRateLimitGuard extends RateLimitGuard {
///   UserRateLimitGuard([super.store]);
///
///   @override
///   String callerOf(RpcGuardContext context) =>
///       context.rpcContext.requireBinding(authUserKey).id;
/// }
/// ```
base class RateLimitGuard implements RpcGuard {
  RateLimitGuard([RateLimitStore? store])
    : store = store ?? InMemoryRateLimitStore();

  final RateLimitStore store;

  /// Who the call counts against. By default the address of the peer, with
  /// IPv6 peers grouped by their /64 prefix; see [rpcPeerKey] for apps behind
  /// a proxy.
  FutureOr<String> callerOf(RpcGuardContext context) =>
      peerAddressKey(context.rpcContext.peerAddress);

  @override
  Future<void> canActivate(RpcGuardContext context) async {
    final limits = readPolicyMetadata(context, rateLimitMetadataKey, _parse);
    if (limits.isEmpty) return;
    final method = context.procedure.rpcMethod;
    final caller = await callerOf(context);
    for (final (index, limit) in limits.indexed) {
      final wait = await store.take(
        '$method:$index:$caller',
        maxCalls: limit.maxCalls,
        window: Duration(seconds: limit.windowSeconds),
      );
      if (wait != null) {
        throw RpcException.resourceExhausted(
          'Too many calls. Try again later.',
          retryAfter: wait,
        );
      }
    }
  }
}

RateLimit _parse(JsonObject metadata) => switch (metadata) {
  {
    _maxCallsField: final int maxCalls,
    _windowSecondsField: final int windowSeconds,
  }
      when maxCalls > 0 && windowSeconds > 0 =>
    RateLimit(maxCalls: maxCalls, windowSeconds: windowSeconds),
  _ => throw ArgumentError.value(
    metadata,
    'metadata',
    'Rate limit metadata needs a positive "$_maxCallsField" and '
        '"$_windowSecondsField".',
  ),
};
