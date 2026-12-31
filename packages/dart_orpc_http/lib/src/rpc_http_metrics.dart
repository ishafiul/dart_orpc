import 'package:dart_orpc_core/dart_orpc_core.dart';

import 'rpc_http_options.dart';

/// Collector-local counters; callers supply only registered route templates.
final class RpcHttpMetricsCollector {
  static const _buckets = [
    0.005,
    0.01,
    0.025,
    0.05,
    0.1,
    0.25,
    0.5,
    1.0,
    2.5,
    5.0,
    10.0,
  ];
  final _started = Stopwatch()..start();
  final Map<String, _RouteMetrics> _routes = {};
  int activeRequests = 0;
  int activeStreams = 0;
  int hookErrors = 0;

  void begin() => activeRequests++;
  void beginStream() => activeStreams++;
  void complete(RpcHttpCompletion event) {
    activeRequests--;
    if (event.streaming) activeStreams--;
    final method =
        const {
          'GET',
          'POST',
          'PUT',
          'PATCH',
          'DELETE',
          'HEAD',
          'OPTIONS',
        }.contains(event.request.method)
        ? event.request.method
        : 'OTHER';
    final key = '$method ${event.route}';
    final route = _routes.putIfAbsent(key, _RouteMetrics.new);
    route.requests++;
    if (event.statusCode >= 400 || event.failed) route.errors++;
    if (event.statusCode == 429 || event.statusCode == 503) route.rejected++;
    route.receivedBytes += event.receivedBytes;
    route.sentBytes += event.sentBytes;
    final seconds =
        event.elapsed.inMicroseconds / Duration.microsecondsPerSecond;
    route.durationSeconds += seconds;
    var low = 0;
    var high = _buckets.length;
    while (low < high) {
      final middle = (low + high) >> 1;
      if (seconds <= _buckets[middle]) {
        high = middle;
      } else {
        low = middle + 1;
      }
    }
    route.buckets[low]++;
  }

  JsonObject snapshot() => {
    'active_requests': activeRequests,
    'active_streams': activeStreams,
    'hook_errors': hookErrors,
    'uptime_seconds': _started.elapsed.inSeconds,
    'routes': {
      for (final entry in _routes.entries)
        entry.key: {
          'requests': entry.value.requests,
          'errors': entry.value.errors,
          'rejected': entry.value.rejected,
          'received_bytes': entry.value.receivedBytes,
          'sent_bytes': entry.value.sentBytes,
          'duration_seconds_sum': entry.value.durationSeconds,
          'duration_seconds_buckets': _cumulativeBuckets(entry.value),
        },
    },
  };

  Map<String, int> _cumulativeBuckets(_RouteMetrics route) {
    var count = 0;
    return {
      for (var index = 0; index < _buckets.length; index++)
        '${_buckets[index]}': count += route.buckets[index],
      '+Inf': route.requests,
    };
  }
}

/// The process figures and what [collector] has counted in the Prometheus
/// text format, version 0.0.4.
String prometheusMetrics({
  required int residentMemoryBytes,
  required int uptimeSeconds,
  required RpcHttpMetricsCollector? collector,
}) {
  final text = StringBuffer();
  void family(
    String name,
    String type,
    String help,
    Iterable<(String labels, num value)> samples,
  ) {
    text
      ..writeln('# HELP $name $help')
      ..writeln('# TYPE $name $type');
    for (final (labels, value) in samples) {
      text.writeln('$name$labels $value');
    }
  }

  family(
    'process_resident_memory_bytes',
    'gauge',
    'Resident memory of the process.',
    [('', residentMemoryBytes)],
  );
  family('dart_orpc_uptime_seconds', 'gauge', 'Time since the app started.', [
    ('', uptimeSeconds),
  ]);
  if (collector == null) return text.toString();
  family(
    'dart_orpc_http_active_requests',
    'gauge',
    'Requests being answered, streams included.',
    [('', collector.activeRequests)],
  );
  family(
    'dart_orpc_http_active_streams',
    'gauge',
    'Streaming responses being sent.',
    [('', collector.activeStreams)],
  );
  family(
    'dart_orpc_hook_errors_total',
    'counter',
    'Errors thrown by observers and completion hooks.',
    [('', collector.hookErrors)],
  );

  final routes = [
    for (final MapEntry(:key, :value) in collector._routes.entries)
      (_routeLabels(key), value),
  ];
  void perRoute(String name, String help, int Function(_RouteMetrics) count) =>
      family(name, 'counter', help, [
        for (final (labels, route) in routes) ('{$labels}', count(route)),
      ]);
  perRoute(
    'dart_orpc_http_requests_total',
    'Requests answered.',
    (route) => route.requests,
  );
  perRoute(
    'dart_orpc_http_request_errors_total',
    'Requests answered with a status from 400 or that failed.',
    (route) => route.errors,
  );
  perRoute(
    'dart_orpc_http_requests_rejected_total',
    'Requests answered with 429 or 503.',
    (route) => route.rejected,
  );
  perRoute(
    'dart_orpc_http_received_bytes_total',
    'Request body bytes received.',
    (route) => route.receivedBytes,
  );
  perRoute(
    'dart_orpc_http_sent_bytes_total',
    'Response body bytes sent.',
    (route) => route.sentBytes,
  );

  const duration = 'dart_orpc_http_request_duration_seconds';
  text
    ..writeln('# HELP $duration Time to answer a request, streams included.')
    ..writeln('# TYPE $duration histogram');
  for (final (labels, route) in routes) {
    for (final MapEntry(key: bound, value: count)
        in collector._cumulativeBuckets(route).entries) {
      text.writeln('${duration}_bucket{$labels,le="$bound"} $count');
    }
    text
      ..writeln('${duration}_sum{$labels} ${route.durationSeconds}')
      ..writeln('${duration}_count{$labels} ${route.requests}');
  }
  return text.toString();
}

/// The labels of [key], the method and the route template.
String _routeLabels(String key) {
  final space = key.indexOf(' ');
  final route = key
      .substring(space + 1)
      .replaceAll(r'\', r'\\')
      .replaceAll('"', r'\"')
      .replaceAll('\n', r'\n');
  return 'method="${key.substring(0, space)}",route="$route"';
}

final class _RouteMetrics {
  int requests = 0;
  int errors = 0;
  int rejected = 0;
  int receivedBytes = 0;
  int sentBytes = 0;
  double durationSeconds = 0;
  final List<int> buckets = List.filled(
    RpcHttpMetricsCollector._buckets.length + 1,
    0,
  );
}
