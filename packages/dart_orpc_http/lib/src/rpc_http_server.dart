import 'dart:async';
import 'dart:io';

import 'rpc_http_upgrade_handler.dart';
import 'server/request_tracker.dart';

/// How long a graceful close waits for active requests. Not exported.
const Duration defaultGracePeriod = Duration(seconds: 30);

/// The running server of an app that listens on [server]. Not exported.
RpcHttpServer createRpcHttpServer({
  required HttpServer server,
  required RequestTracker requests,
  required List<RpcHttpUpgradeHandler> upgradeHandlers,
  required Future<void> Function() closeProviders,
  required void Function() onStopped,
}) => RpcHttpServer._(
  server: server,
  requests: requests,
  upgradeHandlers: upgradeHandlers,
  closeProviders: closeProviders,
  onStopped: onStopped,
);

/// A running app: where it listens, and how to stop it.
final class RpcHttpServer {
  RpcHttpServer._({
    required HttpServer server,
    required RequestTracker requests,
    required List<RpcHttpUpgradeHandler> upgradeHandlers,
    required Future<void> Function() closeProviders,
    required void Function() onStopped,
  }) : _server = server,
       _requests = requests,
       _upgradeHandlers = upgradeHandlers,
       _closeProviders = closeProviders,
       _onStopped = onStopped;

  final HttpServer _server;
  final RequestTracker _requests;
  final List<RpcHttpUpgradeHandler> _upgradeHandlers;
  final Future<void> Function() _closeProviders;
  final void Function() _onStopped;
  Future<void>? _closing;

  int get port => _server.port;
  InternetAddress get address => _server.address;

  Future<void> close({
    Duration gracePeriod = defaultGracePeriod,
    bool force = false,
  }) {
    return _closing ??= _close(gracePeriod: gracePeriod, force: force);
  }

  Future<void> _close({
    required Duration gracePeriod,
    required bool force,
  }) async {
    _requests.stopAccepting();
    (Object, StackTrace)? failure;
    try {
      await _closeServer(gracePeriod: gracePeriod, force: force);
    } catch (error, stackTrace) {
      failure = (error, stackTrace);
    }
    _onStopped();
    try {
      await _closeProviders();
    } catch (error, stackTrace) {
      failure ??= (error, stackTrace);
    }

    final closeFailure = failure;
    if (closeFailure != null) {
      Error.throwWithStackTrace(closeFailure.$1, closeFailure.$2);
    }
  }

  Future<void> _closeServer({
    required Duration gracePeriod,
    required bool force,
  }) async {
    final serverClosing = _server.close(force: force);
    if (force) {
      _requests.cancelAll();
      await Future.wait([
        for (final handler in _upgradeHandlers)
          handler.close(gracePeriod: Duration.zero),
      ]);
      await serverClosing;
      return;
    }

    final handlerClosing = Future.wait([
      for (final handler in _upgradeHandlers)
        handler.close(gracePeriod: gracePeriod),
    ]);
    final drained = await Future.any([
      Future.wait([_requests.whenIdle, handlerClosing]).then((_) => true),
      Future<void>.delayed(gracePeriod).then((_) => false),
    ]);

    if (!drained) {
      _requests.cancelAll();
      await Future.wait([
        for (final handler in _upgradeHandlers)
          handler.close(gracePeriod: Duration.zero),
      ]);
      await _server.close(force: true);
    }
    await serverClosing;
  }
}
