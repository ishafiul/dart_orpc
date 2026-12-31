import 'dart:convert';
import 'dart:io';

import 'telemetry_model.dart';

const _logsPath = 'v1/logs';
const _tracesPath = 'v1/traces';
const _serverSpanKind = 2;

/// The answers the OTLP specification asks clients to retry.
const _retryableStatuses = {429, 502, 503, 504};

/// Sends logs and spans to an OpenTelemetry collector with OTLP/HTTP, JSON
/// encoding: `POST {endpoint}/v1/logs` and `POST {endpoint}/v1/traces`.
///
/// Point [endpoint] at a collector or a backend that accepts OTLP, such as
/// `http://localhost:4318`. [headers] carry authentication, such as an API key.
///
/// A failed connection and the answers 429, 502, 503 and 504 throw
/// [RpcRetryableExportException], so the logger tries again. A collector that
/// lost the connection after it took a batch gets that batch twice.
final class RpcOtlpHttpExporter implements RpcTelemetryExporter {
  RpcOtlpHttpExporter({
    required this.endpoint,
    this.headers = const {},
    this.scopeName = 'dart_orpc_logger',
    this.compress = false,
    HttpClient? client,
  }) : _injectedClient = client;

  final Uri endpoint;
  final Map<String, String> headers;

  /// The instrumentation scope of exported spans.
  final String scopeName;

  /// Whether request bodies are sent with gzip.
  final bool compress;
  final HttpClient? _injectedClient;
  HttpClient? _ownClient;

  HttpClient get _client => _injectedClient ?? (_ownClient ??= HttpClient());

  @override
  Future<void> export(RpcTelemetryBatch batch) async {
    final [logs, spans] = await Future.wait([
      if (batch.logs.isEmpty)
        Future.value()
      else
        _post(_logsPath, encodeOtlpLogs(batch)),
      if (batch.spans.isEmpty)
        Future.value()
      else
        _post(_tracesPath, encodeOtlpSpans(batch, scopeName: scopeName)),
    ]);
    final failures = [?logs, ?spans];
    if (failures.isEmpty) return;
    final message = failures.map((failure) => failure.message).join(' ');
    if (!failures.any((failure) => failure.retryable)) {
      throw HttpException(message, uri: endpoint);
    }
    Duration? longestWait;
    for (final _PostFailure(:retryAfter) in failures) {
      if (retryAfter != null &&
          (longestWait == null || retryAfter > longestWait)) {
        longestWait = retryAfter;
      }
    }
    throw RpcRetryableExportException(
      message,
      retryAfter: longestWait,
      remaining: RpcTelemetryBatch(
        resource: batch.resource,
        logs: logs == null ? const [] : batch.logs,
        spans: spans == null ? const [] : batch.spans,
      ),
    );
  }

  @override
  Future<void> shutdown() async => _ownClient?.close();

  /// Posts [body] and returns what went wrong, if anything.
  Future<_PostFailure?> _post(String path, Map<String, Object?> body) async {
    final uri = _resolve(path);
    final json = utf8.encode(jsonEncode(body));
    try {
      final request = await _client.postUrl(uri);
      request.headers.contentType = ContentType.json;
      if (compress) {
        request.headers.set(HttpHeaders.contentEncodingHeader, 'gzip');
      }
      headers.forEach(request.headers.set);
      request.add(compress ? gzip.encode(json) : json);
      final response = await request.close();
      await response.drain<void>();
      final status = response.statusCode;
      if (status >= 200 && status < 300) return null;
      return _PostFailure(
        'OTLP export to $uri failed with $status.',
        retryable: _retryableStatuses.contains(status),
        retryAfter: _retryAfter(
          response.headers.value(HttpHeaders.retryAfterHeader),
        ),
      );
    } on IOException catch (error) {
      return _PostFailure(
        'OTLP export to $uri failed: $error.',
        retryable: true,
      );
    }
  }

  Uri _resolve(String path) {
    final base = endpoint.path.endsWith('/')
        ? endpoint
        : endpoint.replace(path: '${endpoint.path}/');
    return base.resolve(path);
  }
}

final class _PostFailure {
  const _PostFailure(this.message, {required this.retryable, this.retryAfter});

  final String message;
  final bool retryable;
  final Duration? retryAfter;
}

/// Reads a `Retry-After` header: seconds, or an HTTP date.
Duration? _retryAfter(String? header) {
  if (header == null) return null;
  if (int.tryParse(header.trim()) case final seconds?) {
    return Duration(seconds: seconds);
  }
  try {
    return HttpDate.parse(header).difference(DateTime.now());
  } on HttpException {
    return null;
  }
}

/// [batch]'s log records as an OTLP `ExportLogsServiceRequest`.
Map<String, Object?> encodeOtlpLogs(RpcTelemetryBatch batch) {
  final byScope = <String, List<RpcLogRecord>>{};
  for (final record in batch.logs) {
    (byScope[record.scope] ??= []).add(record);
  }
  return {
    'resourceLogs': [
      {
        'resource': {'attributes': _attributes(batch.resource.toAttributes())},
        'scopeLogs': [
          for (final MapEntry(key: scope, value: records) in byScope.entries)
            {
              'scope': {'name': scope},
              'logRecords': [for (final record in records) _logRecord(record)],
            },
        ],
      },
    ],
  };
}

/// [batch]'s spans as an OTLP `ExportTraceServiceRequest`.
Map<String, Object?> encodeOtlpSpans(
  RpcTelemetryBatch batch, {
  required String scopeName,
}) => {
  'resourceSpans': [
    {
      'resource': {'attributes': _attributes(batch.resource.toAttributes())},
      'scopeSpans': [
        {
          'scope': {'name': scopeName},
          'spans': [for (final span in batch.spans) _span(span)],
        },
      ],
    },
  ],
};

Map<String, Object?> _logRecord(RpcLogRecord record) => {
  'timeUnixNano': _nanos(record.timestamp),
  'observedTimeUnixNano': _nanos(record.timestamp),
  'severityNumber': record.severity.number,
  'severityText': record.severity.label,
  'body': {'stringValue': record.message},
  'attributes': _attributes({
    ...record.attributes,
    'exception.stacktrace': ?record.stackTrace?.toString(),
  }),
  'traceId': ?record.traceId,
  'spanId': ?record.spanId,
};

Map<String, Object?> _span(RpcSpanRecord span) => {
  'traceId': span.traceId,
  'spanId': span.spanId,
  'parentSpanId': ?span.parentSpanId,
  'name': span.name,
  'kind': _serverSpanKind,
  'startTimeUnixNano': _nanos(span.start),
  'endTimeUnixNano': _nanos(span.end),
  'attributes': _attributes(span.attributes),
  'events': [
    for (final event in span.events)
      {
        'timeUnixNano': _nanos(event.timestamp),
        'name': event.name,
        'attributes': _attributes(event.attributes),
      },
  ],
  'status': {'code': span.status.index, 'message': ?span.statusMessage},
};

String _nanos(DateTime time) => '${time.microsecondsSinceEpoch * 1000}';

List<Map<String, Object?>> _attributes(RpcAttributes attributes) => [
  for (final MapEntry(:key, :value) in attributes.entries)
    if (value != null) {'key': key, 'value': _anyValue(value)},
];

Map<String, Object?> _anyValue(Object value) => switch (value) {
  String() => {'stringValue': value},
  bool() => {'boolValue': value},
  int() => {'intValue': '$value'},
  double() when value.isFinite => {'doubleValue': value},
  // JSON has no such numbers; protobuf's JSON mapping spells them `NaN`,
  // `Infinity` and `-Infinity`, as `toString` does.
  double() => {'doubleValue': value.toString()},
  Iterable() => {
    'arrayValue': {
      'values': [
        for (final item in value)
          if (item != null) _anyValue(item),
      ],
    },
  },
  _ => {'stringValue': value.toString()},
};
