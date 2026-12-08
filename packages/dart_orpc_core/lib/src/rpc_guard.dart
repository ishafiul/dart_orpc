import 'dart:async';

import 'procedure_metadata.dart';
import 'rpc_context.dart';

/// What a guard sees of a call: its context, its procedure and its input.
///
/// A guard can [bind] typed values, such as the authenticated user, for the
/// guards after it and for the handler.
final class RpcGuardContext {
  RpcGuardContext({
    required RpcContext rpcContext,
    required this.procedure,
    this.input,
  }) : _rpcContext = rpcContext;

  RpcContext _rpcContext;

  /// The call's context, with the values earlier guards bound.
  RpcContext get rpcContext => _rpcContext;

  final ProcedureMetadata procedure;
  final Object? input;

  /// Binds [value] under [key] for the rest of the call: the guards after
  /// this one and the handler read it with [RpcContext.binding]. A later
  /// bind of the same key replaces it.
  void bind<T extends Object>(RpcContextKey<T> key, T value) {
    _rpcContext = _rpcContext.copyWith(
      bindings: _rpcContext.bindings.withValue(key, value),
    );
  }
}

abstract interface class RpcGuard {
  /// Throws, typically an `RpcException`, to refuse the call.
  FutureOr<void> canActivate(RpcGuardContext context);
}

/// Runs [guards] in order and returns [rpcContext] with the values they
/// bound, for the handler. The first guard that throws stops the call.
Future<RpcContext> runRpcGuards(
  Iterable<RpcGuard> guards, {
  required RpcContext rpcContext,
  required ProcedureMetadata procedure,
  Object? input,
}) async {
  final iterator = guards.iterator;
  if (!iterator.moveNext()) return rpcContext;
  final guardContext = RpcGuardContext(
    rpcContext: rpcContext,
    procedure: procedure,
    input: input,
  );
  do {
    await iterator.current.canActivate(guardContext);
  } while (iterator.moveNext());
  return guardContext.rpcContext;
}
