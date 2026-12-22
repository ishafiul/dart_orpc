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
    if (path == _path) return _answer(request, _options.check);
    if (path == _livenessPath) return _answer(request, null);
    if (path == _readinessPath) return _answer(request, _checkReadiness);
    return null;
  }

  Future<bool> _checkReadiness() async =>
      (_isReady?.call() ?? true) &&
      await (_options.readinessCheck?.call() ?? _options.check?.call() ?? true);

  /// Answers whether [check] passes in time; without one, the process being
  /// able to answer is the check.
  Future<RpcHttpResponse> _answer(
    RpcHttpRequest request,
    FutureOr<bool> Function()? check,
  ) async {
    if (request.method != 'GET') {
      return methodNotAllowedResponse(
        'Health endpoint only accepts GET requests.',
        allow: 'GET',
      );
    }

    var isHealthy = true;
    try {
      isHealthy =
          check == null ||
          await Future<bool>.sync(check).timeout(_options.checkTimeout);
    } catch (_) {
      isHealthy = false;
    }

    return jsonResponse(
      isHealthy ? HttpStatus.ok : HttpStatus.serviceUnavailable,
      {
        'status': isHealthy ? 'up' : 'down',
        'timestamp': DateTime.now().toIso8601String(),
      },
    );
  }
}

String? _normalized(String? path) => path == null ? null : normalizePath(path);
