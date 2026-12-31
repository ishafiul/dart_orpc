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

  /// Since the app was created, for a handler without a collector.
  final Stopwatch _uptime = Stopwatch()..start();

  /// Answers a request at the metrics path, or returns null.
  RpcHttpResponse? handle(RpcHttpRequest request, {required String path}) {
    if (path != _path) return null;
    if (!isReadRequest(request)) {
      return methodNotAllowedResponse(
        'Metrics endpoint only accepts GET and HEAD requests.',
        allow: 'GET, HEAD',
      );
    }

    return jsonResponse(HttpStatus.ok, {
      'pid': pid,
      'memory_usage': ProcessInfo.currentRss,
      'uptime_seconds': _uptime.elapsed.inSeconds,
      ...?_collector?.snapshot(),
    });
  }
}
