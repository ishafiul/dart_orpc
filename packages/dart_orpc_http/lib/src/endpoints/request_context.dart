import 'dart:async';

import 'package:dart_orpc_core/dart_orpc_core.dart';

import '../message/rpc_http_request.dart';
import '../message/rpc_http_response_control.dart';
import '../routing/request_path.dart';

typedef RpcContextFactory = FutureOr<RpcContext> Function(
  RpcHttpRequest request,
);

/// The request's context: no Future unless [contextFactory] returns one.
FutureOr<RpcContext> buildRequestContext(
  RpcHttpRequest request, {
  required String path,
  required RpcContextBindings bindings,
  RpcContextFactory? contextFactory,
}) {
  final localBindings = bindings.toBuilder()
    // Before the request's bindings: middleware behind a proxy may know the
    // client's address better.
    ..set(rpcPeerKey, RpcPeer.lazy(() => request.remoteAddress))
    ..addAll(request.bindings)
    ..set(rpcHttpResponseKey, RpcHttpResponseControl());
  if (request.requestId case final id?) {
    localBindings.set(rpcRequestIdKey, id);
  }
  if (contextFactory != null) {
    RpcContext complete(RpcContext context) => context.copyWith(
      bindings: (localBindings..addAll(context.bindings)).build(),
      cancellation: request.cancellation,
    );
    final context = contextFactory(request);
    return context is Future<RpcContext>
        ? context.then(complete)
        : complete(context);
  }

  return RpcContext(
    headers: request.headers,
    httpMethod: request.method,
    path: decodeRequestPath(path),
    bindings: localBindings.build(),
    cancellation: request.cancellation,
  );
}
