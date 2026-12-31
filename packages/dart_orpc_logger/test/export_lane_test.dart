import 'dart:async';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_logger/dart_orpc_logger.dart';
import 'package:dart_orpc_logger/src/export_lane.dart';
import 'package:test/test.dart';

import 'support.dart';

const _resource = RpcTelemetryResource(serviceName: 'test');
const _retry = RetryPolicy(
  initialDelay: Duration(seconds: 1),
  maxDelay: Duration(seconds: 3),
  jitter: 0,
);

RpcTelemetryBatch _batch(List<String> messages) => RpcTelemetryBatch(
  resource: _resource,
  logs: [for (final message in messages) record(message)],
);

void main() {
  late _FlakyExporter exporter;
  late List<String> failures;

  setUp(() {
    exporter = _FlakyExporter();
    failures = [];
  });

  ExportLane lane(
    Delay delay, {
    RetryPolicy retry = _retry,
    int maxRecords = 100,
  }) => ExportLane(
    exporter,
    exportTimeout: const Duration(seconds: 5),
    retry: retry,
    maxRecords: maxRecords,
    maxBatchSize: 2,
    onFailure: (error, _) => failures.add('$error'),
    delay: delay,
  );

  test('Given an exporter that recovers When a batch fails Then it is sent again after the backoff or the longer wait it asked for', () async {
    final delay = RecordingDelay();
    exporter
      ..refusals = 2
      ..retryAfter = const Duration(milliseconds: 1500);
    final exports = lane(delay);

    await exports.add(_batch(['a']));
    await pumpEventQueue();

    expect(exporter.attempts, [
      ['a'],
      ['a'],
      ['a'],
    ]);
    expect(delay.waits, const [
      Duration(milliseconds: 1500),
      Duration(seconds: 2),
    ]);
    expect(failures, isEmpty);
  });

  test('Given an exporter that stays down When the attempts are used up Then the batch is reported once', () async {
    exporter.refusals = 3;
    final exports = lane(RecordingDelay());

    await exports.add(_batch(['a']));
    await pumpEventQueue();
    await exports.add(_batch(['b']));

    expect(exporter.attempts, hasLength(4));
    expect(exporter.attempts.last, ['b']);
    expect(failures, ['collector down']);
  });

  test(
    'Given retries are off When a batch fails Then it is reported at once',
    () async {
      exporter.refusals = 1;
      final exports = lane(
        RecordingDelay(),
        retry: const RetryPolicy(maxAttempts: 1),
      );

      await exports.add(_batch(['a']));

      expect(exporter.attempts, hasLength(1));
      expect(failures, ['collector down']);
    },
  );

  group('Given a batch that waits for its next attempt', () {
    late _HeldDelay delay;
    late ExportLane exports;

    setUp(() async {
      delay = _HeldDelay();
      exporter.refusals = 1;
      exports = lane(delay, maxRecords: 4);
      await exports.add(_batch(['a']));
    });

    test(
      'When more arrive Then they follow in order in merged batches',
      () async {
        await exports.add(_batch(['b']));
        await exports.add(_batch(['c']));
        await exports.add(_batch(['d']));
        expect(exporter.attempts, hasLength(1));

        delay.release();
        await pumpEventQueue();

        expect(exporter.attempts.skip(1), [
          ['a'],
          ['b', 'c'],
          ['d'],
        ]);
        expect(failures, isEmpty);
      },
    );

    test('When too many arrive Then the oldest are dropped', () async {
      await exports.add(_batch(['b', 'c']));
      await exports.add(_batch(['d', 'e']));

      delay.release();
      await pumpEventQueue();

      expect(exporter.attempts.skip(1), [
        ['b', 'c'],
        ['d', 'e'],
      ]);
      expect(failures.single, contains('Dropped 1 records'));
    });

    test(
      'When the lane closes Then it tries once more without waiting',
      () async {
        await exports.add(_batch(['b']));
        await exports.close();

        expect(exporter.attempts.skip(1), [
          ['a'],
          ['b'],
        ]);
        expect(exporter.shutdowns, 1);
        expect(failures, isEmpty);
      },
    );

    test('When the lane closes and the exporter is still down Then it gives up everything', () async {
      exporter.refusals = 10;
      await exports.add(_batch(['b', 'c']));
      await exports.close();

      expect(exporter.attempts, hasLength(2));
      expect(exporter.shutdowns, 1);
      expect(failures, ['collector down', contains('Dropped 2 records')]);
    });
  });
}

final class _FlakyExporter implements RpcTelemetryExporter {
  final List<List<String>> attempts = [];
  var refusals = 0;
  Duration? retryAfter;
  var shutdowns = 0;

  @override
  Future<void> export(RpcTelemetryBatch batch) async {
    attempts.add([for (final log in batch.logs) log.message]);
    if (refusals == 0) return;
    refusals--;
    throw RpcRetryableExportException(
      'collector down',
      remaining: batch,
      retryAfter: retryAfter,
    );
  }

  @override
  Future<void> shutdown() async => shutdowns++;
}

final class _HeldDelay implements Delay {
  final Completer<void> _released = Completer();

  void release() => _released.complete();

  @override
  Future<void> wait(
    Duration duration, {
    RpcCancellationSignal cancellation = RpcCancellationSignal.none,
  }) async {
    await Future.any([_released.future, cancellation.cancelled]);
    cancellation.throwIfCancelled();
  }
}
