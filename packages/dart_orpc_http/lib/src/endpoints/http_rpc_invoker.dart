import 'package:dart_orpc_core/dart_orpc_core.dart';

import '../message/rpc_http_response_control.dart';

/// The [RpcInvoker] HTTP apps bind under [rpcInvokerKey]: it calls
/// [procedures], maps errors with [mapError], and keeps each call's HTTP
/// response control to itself. Not exported.
RpcInvoker createHttpRpcInvoker(
  RpcProcedureRegistry procedures, {
  RpcErrorMapper? mapError,
}) => _HttpCallInvoker(RpcRegistryInvoker(procedures, mapError: mapError));

/// Gives each in-process call its own HTTP response control, so a called
/// procedure cannot change the headers, cookies or status of the HTTP
/// response of the call that invoked it.
final class _HttpCallInvoker implements RpcInvoker {
  const _HttpCallInvoker(this._inner);

  final RpcInvoker _inner;

  @override
  Future<Object?> invoke(RpcContext context, String method, [Object? input]) =>
      _inner.invoke(_isolated(context), method, input);

  @override
  Stream<Object?> invokeStream(
    RpcContext context,
    String method, [
    Object? input,
  ]) => _inner.invokeStream(_isolated(context), method, input);

  static RpcContext _isolated(RpcContext context) =>
      context.binding(rpcHttpResponseKey) == null
      ? context
      : context.copyWith(
          bindings: context.bindings.withValue(
            rpcHttpResponseKey,
            RpcHttpResponseControl(),
          ),
        );
}
