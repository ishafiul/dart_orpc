import 'dart:async';

import 'package:dart_orpc_core/dart_orpc_core.dart';

/// The requests an app is serving, and whether it still takes new ones.
final class RequestTracker {
  final Set<RpcCancellationSource> _active = {};
  Completer<void>? _idle;
  var _accepting = true;

  bool get isAccepting => _accepting;

  /// Admits a request, or returns null at [limit] or while shutting down.
  RpcCancellationSource? begin(int? limit) {
    if (!_accepting || (limit != null && _active.length >= limit)) {
      return null;
    }
    final source = RpcCancellationSource();
    _active.add(source);
    return source;
  }

  void stopAccepting() {
    _accepting = false;
  }

  void end(RpcCancellationSource source) {
    _active.remove(source);
    if (_active.isEmpty) {
      _idle?.complete();
      _idle = null;
    }
  }

  /// Completes once no request is active.
  Future<void> get whenIdle {
    if (_active.isEmpty) {
      return Future<void>.value();
    }
    return (_idle ??= Completer<void>()).future;
  }

  void cancelAll() {
    for (final source in _active.toList(growable: false)) {
      source.cancel();
    }
  }
}
