import 'rpc_context.dart';
import 'rpc_exception.dart';

/// Turns an application exception into the [RpcException] a client gets,
/// or returns null to leave it to the default: a generic `INTERNAL_ERROR`.
///
/// One mapper serves every transport, so a domain error such as
/// `NotFoundError` answers the same over RPC, REST, SSE and WebSocket:
///
/// ```dart
/// RpcException? mapError(Object error, StackTrace stackTrace) =>
///     switch (error) {
///       NotFoundError(:final message) => RpcException.notFound(message),
///       _ => null,
///     };
/// ```
///
/// It only sees errors that are not already an [RpcException]. The original
/// error is still reported to the app's error hooks.
typedef RpcErrorMapper = RpcException? Function(
  Object error,
  StackTrace stackTrace,
);

/// The app's [RpcErrorMapper] in a call's context bindings, for transports
/// that only have the context, such as WebSocket connections.
const rpcErrorMapperKey = RpcContextKey<RpcErrorMapper>(
  'dart_orpc.errorMapper',
);

/// [error] as the [RpcException] a client gets: itself when it is one, else
/// what [mapError] returns, else `INTERNAL_ERROR`. A mapper that throws
/// counts as returning null, so a broken mapper never leaks its own error.
RpcException toRpcException(
  Object error,
  StackTrace stackTrace, {
  RpcErrorMapper? mapError,
}) {
  if (error is RpcException) return error;
  if (mapError != null) {
    try {
      final mapped = mapError(error, stackTrace);
      if (mapped != null) return mapped;
    } on Object {
      // Fall through to the generic error.
    }
  }
  return RpcException.internalError();
}
