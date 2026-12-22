import 'rpc_context.dart';
import 'rpc_error_mapper.dart';
import 'rpc_exception.dart';
import 'rpc_procedure_registry.dart';
import 'rpc_request.dart';

/// Calls procedures in this process, the way a remote call runs them.
///
/// A call decodes and validates the input, runs the procedure's guards
/// against the given context, runs the handler and validates and encodes the
/// output. It returns the same JSON-shaped value a transport would send. Any
/// failure surfaces as an [RpcException], with the code and message a remote
/// caller would get.
///
/// HTTP middleware and context factories do not run: the context passed in
/// stands for an already-received call.
abstract interface class RpcInvoker {
  /// Calls the unary procedure [method] with [input] as [context]'s caller.
  Future<Object?> invoke(RpcContext context, String method, [Object? input]);

  /// Subscribes to the server-stream procedure [method] with [input] as
  /// [context]'s caller. Cancelling the subscription stops the procedure.
  Stream<Object?> invokeStream(
    RpcContext context,
    String method, [
    Object? input,
  ]);
}

/// The [RpcInvoker] of the app serving a call. Apps bind it in every call's
/// context; read it through [RpcContextInvocation].
const rpcInvokerKey = RpcContextKey<RpcInvoker>('dart_orpc.invoker');

/// An [RpcInvoker] over [procedures].
///
/// Errors that are not [RpcException]s go through [mapError], as they would
/// for a remote call; the original error stays available as the resulting
/// exception's [RpcException.diagnostic], which is never sent to clients.
final class RpcRegistryInvoker implements RpcInvoker {
  const RpcRegistryInvoker(this.procedures, {this.mapError});

  final RpcProcedureRegistry procedures;
  final RpcErrorMapper? mapError;

  @override
  Future<Object?> invoke(
    RpcContext context,
    String method, [
    Object? input,
  ]) async {
    try {
      return await procedures.dispatchUnary(
        context,
        RpcRequest(method: method, input: input),
        headers: HeaderBindingMode.fillAbsent,
      );
    } catch (error, stackTrace) {
      Error.throwWithStackTrace(_toRpcException(error, stackTrace), stackTrace);
    }
  }

  @override
  Stream<Object?> invokeStream(
    RpcContext context,
    String method, [
    Object? input,
  ]) => procedures
      .dispatchStream(
        context,
        RpcRequest(method: method, input: input),
        headers: HeaderBindingMode.fillAbsent,
      )
      .handleError((Object error, StackTrace stackTrace) {
        Error.throwWithStackTrace(
          _toRpcException(error, stackTrace),
          stackTrace,
        );
      });

  RpcException _toRpcException(Object error, StackTrace stackTrace) {
    if (error is RpcException) return error;
    final mapped = toRpcException(error, stackTrace, mapError: mapError);
    return mapped.diagnostic != null
        ? mapped
        : RpcException(
            code: mapped.code,
            message: mapped.message,
            details: mapped.details,
            diagnostic: error,
          );
  }
}

/// Calls other procedures as this context's caller, for example to run a
/// tool an LLM chose on behalf of the signed-in user:
///
/// ```dart
/// final result = await context.invoke('product.search', {'query': 'tent'});
/// ```
///
/// The called procedure sees this context: the same headers and bindings, so
/// its guards authorize the same caller, and the same cancellation, so it
/// stops when this call does.
extension RpcContextInvocation on RpcContext {
  /// See [RpcInvoker.invoke].
  Future<Object?> invoke(String method, [Object? input]) =>
      _invoker.invoke(this, method, input);

  /// See [RpcInvoker.invokeStream].
  Stream<Object?> invokeStream(String method, [Object? input]) =>
      _invoker.invokeStream(this, method, input);

  RpcInvoker get _invoker =>
      binding(rpcInvokerKey) ??
      (throw StateError(
        'This RpcContext has no RpcInvoker. Calls served by an RpcHttpApp '
        'have one; bind rpcInvokerKey in a context built by hand.',
      ));
}
