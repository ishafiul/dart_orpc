import 'dart:io';

import '../message/json_response.dart';
import '../message/rpc_http_request.dart';
import '../message/rpc_http_response.dart';
import '../routing/request_path.dart';
import '../rpc_http_metrics.dart';
import 'endpoint_options.dart';

/// Answers the metrics path with process figures and what the app's
/// collector has counted.
final class MetricsEndpoint {
  MetricsEndpoint(RpcHttpMetricsOptions options, this._collector)
    : _path = normalizePath(options.path);

  final String _path;
  final RpcHttpMetricsCollector? _collector;

  /// Answers a request at the metrics path, or returns null.
  RpcHttpResponse? handle(RpcHttpRequest request, {required String path}) {
    if (path != _path) return null;
    if (request.method != 'GET') {
      return methodNotAllowedResponse(
        'Metrics endpoint only accepts GET requests.',
        allow: 'GET',
      );
    }

    return jsonResponse(HttpStatus.ok, {
      'pid': pid,
      'memory_usage': ProcessInfo.currentRss,
      'uptime_seconds':
          (DateTime.now().millisecondsSinceEpoch - _startTime) ~/ 1000,
      ...?_collector?.snapshot(),
    });
  }
}

final _startTime = DateTime.now().millisecondsSinceEpoch;
