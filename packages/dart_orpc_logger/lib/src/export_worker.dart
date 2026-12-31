import 'dart:async';
import 'dart:isolate';

import 'package:dart_orpc_core/dart_orpc_core.dart';

import 'export_lane.dart';
import 'telemetry_model.dart';

/// A failed export, carried back from the export isolate as text.
final class RpcExportFailure implements Exception {
  const RpcExportFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Runs exporters in their own isolate, so formatting and I/O never take CPU
/// time from the isolate that serves requests.
final class ExportWorker {
  ExportWorker._(this._replies, this._commands, this._onFailure) {
    _replies.handler = _onReply;
  }

  final RawReceivePort _replies;
  final SendPort _commands;
  final void Function(String error, String stackTrace) _onFailure;
  final Map<int, Completer<void>> _pending = {};
  var _nextId = 0;
  var _stopped = false;

  /// Starts a worker that owns [exporters]. Returns null when the exporters
  /// cannot move to another isolate, such as one holding an open `IOSink`.
  ///
  /// [onFailure] gets every failed export, and an error that an exporter
  /// leaves uncaught; the worker goes on.
  static Future<ExportWorker?> spawn(
    List<RpcTelemetryExporter> exporters, {
    required Duration exportTimeout,
    required RetryPolicy retry,
    required int maxRecords,
    required int maxBatchSize,
    required void Function(String error, String stackTrace) onFailure,
  }) async {
    final ready = Completer<SendPort>();
    final replies = RawReceivePort();
    replies.handler = (Object? message) {
      if (message is SendPort) {
        ready.complete(message);
      }
    };
    try {
      await Isolate.spawn(
        _workerMain,
        (
          replies: replies.sendPort,
          exporters: exporters,
          exportTimeout: exportTimeout,
          retry: retry,
          maxRecords: maxRecords,
          maxBatchSize: maxBatchSize,
        ),
        errorsAreFatal: false,
        onError: replies.sendPort,
        onExit: replies.sendPort,
        debugName: 'dart_orpc_logger export',
      );
    } on ArgumentError {
      replies.close();
      return null;
    }
    final commands = await ready.future;
    replies.keepIsolateAlive = false;
    return ExportWorker._(replies, commands, onFailure);
  }

  /// Exports [batch] in the worker. Completes when each exporter is done with
  /// it or keeps it for a retry.
  Future<void> export(RpcTelemetryBatch batch) =>
      _request(_transferable(batch));

  /// Shuts the exporters down and stops the worker.
  Future<void> shutdown() async {
    await _request(null);
    _replies.close();
  }

  Future<void> _request(RpcTelemetryBatch? batch) {
    if (_stopped) {
      _onFailure(_stoppedMessage, '');
      return Future.value();
    }
    final id = _nextId++;
    final reply = Completer<void>();
    _pending[id] = reply;
    _replies.keepIsolateAlive = true;
    _commands.send((id, batch));
    return reply.future;
  }

  static const _stoppedMessage = 'The export isolate stopped.';

  void _onReply(Object? message) {
    switch (message) {
      case final int id:
        _pending.remove(id)?.complete();
      case [final String error, final String? stackTrace]:
        _onFailure(error, stackTrace ?? '');
      case null:
        // The isolate exited: it answers nothing any more.
        _stopped = true;
        for (final reply in _pending.values) {
          _onFailure(_stoppedMessage, '');
          reply.complete();
        }
        _pending.clear();
    }
    if (_pending.isEmpty) {
      _replies.keepIsolateAlive = false;
    }
  }
}

typedef _WorkerSetup = ({
  SendPort replies,
  List<RpcTelemetryExporter> exporters,
  Duration exportTimeout,
  RetryPolicy retry,
  int maxRecords,
  int maxBatchSize,
});

Future<void> _workerMain(_WorkerSetup setup) async {
  final replies = setup.replies;
  final lanes = [
    for (final exporter in setup.exporters)
      ExportLane(
        exporter,
        exportTimeout: setup.exportTimeout,
        retry: setup.retry,
        maxRecords: setup.maxRecords,
        maxBatchSize: setup.maxBatchSize,
        // The shape of an uncaught error's message.
        onFailure: (error, stackTrace) =>
            replies.send(['$error', '$stackTrace']),
      ),
  ];
  final commands = ReceivePort();
  replies.send(commands.sendPort);
  await for (final message in commands) {
    if (message case (final int id, final RpcTelemetryBatch? batch)) {
      await Future.wait([
        for (final lane in lanes)
          batch == null ? lane.close() : lane.add(batch),
      ]);
      replies.send(id);
      if (batch == null) {
        commands.close();
        return;
      }
    }
  }
}

RpcTelemetryBatch _transferable(RpcTelemetryBatch batch) => RpcTelemetryBatch(
  resource: RpcTelemetryResource(
    serviceName: batch.resource.serviceName,
    serviceVersion: batch.resource.serviceVersion,
    environment: batch.resource.environment,
    attributes: _plainAttributes(batch.resource.attributes),
  ),
  logs: [for (final record in batch.logs) _transferableLog(record)],
  spans: [for (final span in batch.spans) _transferableSpan(span)],
);

RpcLogRecord _transferableLog(RpcLogRecord record) {
  final attributes = _plainAttributes(record.attributes);
  if (record.error == null &&
      record.stackTrace == null &&
      identical(attributes, record.attributes)) {
    return record;
  }
  return RpcLogRecord(
    timestamp: record.timestamp,
    severity: record.severity,
    message: record.message,
    scope: record.scope,
    attributes: attributes,
    traceId: record.traceId,
    spanId: record.spanId,
    error: record.error?.toString(),
    stackTrace: switch (record.stackTrace) {
      null => null,
      final stackTrace => StackTrace.fromString('$stackTrace'),
    },
  );
}

RpcSpanRecord _transferableSpan(RpcSpanRecord span) {
  final attributes = _plainAttributes(span.attributes);
  return identical(attributes, span.attributes) &&
          span.events.every(
            (event) =>
                identical(_plainAttributes(event.attributes), event.attributes),
          )
      ? span
      : RpcSpanRecord(
          traceId: span.traceId,
          spanId: span.spanId,
          parentSpanId: span.parentSpanId,
          name: span.name,
          start: span.start,
          end: span.end,
          status: span.status,
          statusMessage: span.statusMessage,
          attributes: attributes,
          events: [
            for (final event in span.events)
              RpcSpanEvent(
                timestamp: event.timestamp,
                name: event.name,
                attributes: _plainAttributes(event.attributes),
              ),
          ],
        );
}

RpcAttributes _plainAttributes(RpcAttributes attributes) {
  if (attributes.values.every(_isPlain)) {
    return attributes;
  }
  return {
    for (final MapEntry(:key, :value) in attributes.entries)
      key: _isPlain(value) ? value : value.toString(),
  };
}

bool _isPlain(Object? value) => switch (value) {
  null || String() || bool() || int() || double() => true,
  List() => value.every(_isPlain),
  _ => false,
};
