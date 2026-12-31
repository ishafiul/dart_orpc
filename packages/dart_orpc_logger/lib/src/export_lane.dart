import 'dart:async';

import 'package:dart_orpc_core/dart_orpc_core.dart';

import 'telemetry_model.dart';

/// Hands batches to one exporter and tries those again that it could not
/// deliver for now, without holding up the other exporters.
///
/// Batches that arrive while one waits for its next attempt queue up behind
/// it, up to [maxRecords]; past that the oldest are given up.
final class ExportLane {
  ExportLane(
    this._exporter, {
    required this.exportTimeout,
    required this.retry,
    required this.maxRecords,
    required this.maxBatchSize,
    required this.onFailure,
    this.delay = const SystemDelay(),
  });

  final RpcTelemetryExporter _exporter;
  final Duration exportTimeout;
  final RetryPolicy retry;
  final int maxRecords;
  final int maxBatchSize;
  final void Function(Object error, StackTrace stackTrace) onFailure;
  final Delay delay;

  final List<_WaitingBatch> _waiting = [];
  final RpcCancellationSource _closing = RpcCancellationSource();
  Future<void>? _retrying;
  var _sendingFirst = false;

  /// Exports [batch], or queues it behind the ones that wait for a retry.
  ///
  /// Completes when the exporter is done with [batch] or it is queued.
  Future<void> add(RpcTelemetryBatch batch) async {
    if (_waiting.isNotEmpty) {
      _enqueue(batch);
      return;
    }
    switch (await _send(batch)) {
      case _Retry(:final failure) when retry.maxAttempts > 1:
        _waiting.add(_WaitingBatch(failure.remaining, attempts: 1));
        _retrying = _retryWaiting(failure.retryAfter);
      case _Retry(:final failure, :final stackTrace):
        onFailure(failure, stackTrace);
      case _Delivered() || _Failed():
        break;
    }
  }

  /// Tries what still waits once more, at once, then shuts the exporter down.
  Future<void> close() async {
    _closing.cancel();
    await _retrying;
    try {
      await _exporter.shutdown().timeout(exportTimeout);
    } on Object catch (error, stackTrace) {
      onFailure(error, stackTrace);
    }
  }

  Future<void> _retryWaiting(Duration? retryAfter) async {
    var failures = 1;
    while (_waiting.isNotEmpty) {
      if (failures > 0) await _pause(failures, retryAfter);
      final first = _waiting.first;
      _sendingFirst = true;
      final outcome = await _send(first.batch);
      _sendingFirst = false;
      switch (outcome) {
        case _Delivered():
          failures = 0;
          _waiting.removeAt(0);
        case _Failed():
          _waiting.removeAt(0);
        case _Retry(:final failure, :final stackTrace):
          failures++;
          retryAfter = failure.retryAfter;
          first
            ..batch = failure.remaining
            ..attempts += 1;
          if (_closing.isCancelled || first.attempts >= retry.maxAttempts) {
            _waiting.removeAt(0);
            onFailure(failure, stackTrace);
          }
      }
      if (_closing.isCancelled && outcome is! _Delivered) {
        _giveUp(_waiting.length, from: 0, reason: 'the logger closed');
      }
    }
  }

  /// Waits for the backoff, or longer when the collector asked for it. Ends
  /// early when the lane closes.
  Future<void> _pause(int failures, Duration? retryAfter) async {
    if (_closing.isCancelled) return;
    final backoff = retry.backoff(failures);
    try {
      await delay.wait(
        retryAfter != null && retryAfter > backoff ? retryAfter : backoff,
        cancellation: _closing.signal,
      );
    } on RpcException {
      return;
    }
  }

  void _enqueue(RpcTelemetryBatch batch) {
    final last = _waiting.last;
    // The first one has attempts behind it and may be on its way.
    if (_waiting.length > 1 &&
        last.batch.length + batch.length <= maxBatchSize) {
      last.batch = RpcTelemetryBatch(
        resource: batch.resource,
        logs: [...last.batch.logs, ...batch.logs],
        spans: [...last.batch.spans, ...batch.spans],
      );
    } else {
      _waiting.add(_WaitingBatch(batch));
    }
    final oldest = _sendingFirst ? 1 : 0;
    var records = 0;
    for (final waiting in _waiting) {
      records += waiting.batch.length;
    }
    var excess = 0;
    while (records > maxRecords && oldest + excess < _waiting.length - 1) {
      records -= _waiting[oldest + excess].batch.length;
      excess++;
    }
    _giveUp(excess, from: oldest, reason: 'too many wait for a retry');
  }

  void _giveUp(int count, {required int from, required String reason}) {
    if (count == 0) return;
    var records = 0;
    for (final waiting in _waiting.getRange(from, from + count)) {
      records += waiting.batch.length;
    }
    _waiting.removeRange(from, from + count);
    onFailure(
      StateError('Dropped $records records of a failing exporter: $reason.'),
      StackTrace.current,
    );
  }

  Future<_Outcome> _send(RpcTelemetryBatch batch) async {
    try {
      await _exporter.export(batch).timeout(exportTimeout);
      return const _Delivered();
    } on RpcRetryableExportException catch (failure, stackTrace) {
      return _Retry(failure, stackTrace);
    } on Object catch (error, stackTrace) {
      onFailure(error, stackTrace);
      return const _Failed();
    }
  }
}

final class _WaitingBatch {
  _WaitingBatch(this.batch, {this.attempts = 0});

  RpcTelemetryBatch batch;
  int attempts;
}

sealed class _Outcome {
  const _Outcome();
}

final class _Delivered extends _Outcome {
  const _Delivered();
}

/// Failed for good, and already reported.
final class _Failed extends _Outcome {
  const _Failed();
}

final class _Retry extends _Outcome {
  const _Retry(this.failure, this.stackTrace);

  final RpcRetryableExportException failure;
  final StackTrace stackTrace;
}
