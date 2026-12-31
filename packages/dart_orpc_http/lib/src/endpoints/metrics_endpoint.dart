import 'dart:io';

import '../message/json_response.dart';
import '../message/rpc_http_request.dart';
import '../message/rpc_http_response.dart';
import '../routing/request_path.dart';
import '../rpc_http_metrics.dart';
import 'basic_auth.dart';
import 'endpoint_options.dart';

/// Answers the metrics path with process figures and what the app's
/// collector has counted.
final class MetricsEndpoint {
  MetricsEndpoint(RpcHttpMetricsOptions options, this._collector)
    : _path = normalizePath(options.path),
      _basicAuth = options.basicAuth;

  final String _path;
  final RpcHttpBasicAuth? _basicAuth;
  final RpcHttpMetricsCollector? _collector;

  /// Since the app was created, for a handler without a collector.
  final Stopwatch _uptime = Stopwatch()..start();

  /// Answers a request at the metrics path, or returns null.
  RpcHttpResponse? handle(RpcHttpRequest request, {required String path}) {
    if (path != _path) return null;
    if (_basicAuth case final basicAuth?) {
      final refusal = requireBasicAuth(request, basicAuth);
      if (refusal != null) return refusal;
    }
    if (!isReadRequest(request)) {
      return methodNotAllowedResponse(
        'Metrics endpoint only accepts GET and HEAD requests.',
        allow: 'GET, HEAD',
      );
    }

    if (_asksForPrometheus(lookupRestHeader(request.headers, 'accept'))) {
      return RpcHttpResponse(
        statusCode: HttpStatus.ok,
        headers: const {
          'content-type': 'text/plain; version=0.0.4; charset=utf-8',
          'vary': 'Accept',
        },
        body: prometheusMetrics(
          residentMemoryBytes: ProcessInfo.currentRss,
          uptimeSeconds: _uptime.elapsed.inSeconds,
          collector: _collector,
        ),
      );
    }
    return jsonResponse(
      HttpStatus.ok,
      {
        'pid': pid,
        'memory_usage': ProcessInfo.currentRss,
        'uptime_seconds': _uptime.elapsed.inSeconds,
        ...?_collector?.snapshot(),
      },
      extraHeaders: const {'vary': 'Accept'},
    );
  }
}

/// Whether [accept] names a text format of Prometheus. A wildcard does not
/// count, and JSON wins when both are named.
bool _asksForPrometheus(String? accept) {
  if (accept == null) return false;
  final types = {
    for (final range in accept.toLowerCase().split(','))
      range.split(';').first.trim(),
  };
  return !types.contains('application/json') &&
      (types.contains('text/plain') ||
          types.contains('application/openmetrics-text'));
}
