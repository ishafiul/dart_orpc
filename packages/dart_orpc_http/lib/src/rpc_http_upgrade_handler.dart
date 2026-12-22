import 'dart:io';

import 'package:dart_orpc_core/dart_orpc_core.dart';

import 'rpc_http_options.dart';

/// Reports a failure from an upgraded connection to
/// [RpcHttpServerOptions.onError] as a [RpcTransportKind.webSocket] event.
///
/// Unlike HTTP exchanges, a connection may report any number of errors.
typedef RpcUpgradeErrorReporter = void Function(
  Object error,
  StackTrace stackTrace, {
  String? rpcMethod,
  String? callId,
});

abstract interface class RpcHttpUpgradeHandler {
  bool canHandle(HttpRequest request);

  /// Handles an upgrade [request]. Call failures go to [reportError].
  Future<void> handle(
    HttpRequest request,
    RpcContext context,
    RpcUpgradeErrorReporter reportError,
  );

  Future<void> close({required Duration gracePeriod});
}
