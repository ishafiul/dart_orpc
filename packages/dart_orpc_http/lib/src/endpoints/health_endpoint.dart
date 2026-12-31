import 'dart:async';
import 'dart:io';

import '../message/json_response.dart';
import '../message/rpc_http_request.dart';
import '../message/rpc_http_response.dart';
import '../routing/request_path.dart';
import 'endpoint_options.dart';

/// Answers the health, liveness and readiness paths of
/// [RpcHttpHealthOptions].
final class HealthEndpoint {
  /// [isReady] is whether the app still accepts requests; readiness fails
  /// while it drains.
  HealthEndpoint(this._options, {bool Function()? isReady})
    : _isReady = isReady,
      _path = normalizePath(_options.path),
      _livenessPath = _normalized(_options.livenessPath),
      _readinessPath = _normalized(_options.readinessPath);

  final RpcHttpHealthOptions _options;
  final bool Function()? _isReady;
  final String _path;
  final String? _livenessPath;
  final String? _readinessPath;

  /// Answers a request at one of the paths, or returns null.
  Future<RpcHttpResponse>? handle(
    RpcHttpRequest request, {
    required String path,
  }) {
    if (path == _path) {
      final check = _options.check;
      return _answer(request, check == null ? null : _health);
    }
    if (path == _livenessPath) return _answer(request, null);
    if (path == _readinessPath) return _answer(request, _readiness);
    return null;
  }

  // Health requests pass the concurrent request limit, so those that come
  // while a check runs share its result: a flood of them runs one check.
  late final _SharedCheck _health = _SharedCheck(
    () => _options.check!(),
    _options.checkTimeout,
  );
  late final _SharedCheck _readiness = _SharedCheck(
    _checkReadiness,
    _options.checkTimeout,
  );

  Future<bool> _checkReadiness() async =>
      (_isReady?.call() ?? true) &&
      await (_options.readinessCheck?.call() ?? _options.check?.call() ?? true);

  /// Answers whether [check] passes in time; without one, the process being
  /// able to answer is the check.
  Future<RpcHttpResponse> _answer(
    RpcHttpRequest request,
    _SharedCheck? check,
  ) async {
    if (!isReadRequest(request)) {
      return methodNotAllowedResponse(
        'Health endpoint only accepts GET and HEAD requests.',
        allow: 'GET, HEAD',
      );
    }

    final isHealthy = check == null || await check.passes();

    return jsonResponse(
      isHealthy ? HttpStatus.ok : HttpStatus.serviceUnavailable,
      {
        'status': isHealthy ? 'up' : 'down',
        'timestamp': DateTime.now().toUtc().toIso8601String(),
      },
    );
  }
}

String? _normalized(String? path) => path == null ? null : normalizePath(path);

/// A check whose result everyone who asks while it runs gets.
final class _SharedCheck {
  _SharedCheck(this._check, this._timeout);

  final FutureOr<bool> Function() _check;
  final Duration _timeout;
  Future<bool>? _running;

  /// Whether the check passes in time. Never fails.
  Future<bool> passes() => _running ??= _run();

  Future<bool> _run() async {
    // Let [_running] be set first.
    await null;
    try {
      return await Future<bool>.sync(_check).timeout(_timeout);
    } catch (_) {
      return false;
    } finally {
      _running = null;
    }
  }
}
