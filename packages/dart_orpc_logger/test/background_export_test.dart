import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_logger/dart_orpc_logger.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  group('Given exporters running in the background isolate', () {
    late HttpServer collector;
    late List<String> paths;
    var status = HttpStatus.ok;

    setUp(() async {
      paths = [];
      status = HttpStatus.ok;
      collector = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      collector.listen((request) async {
        await utf8.decoder.bind(request).join();
        paths.add(request.uri.path);
        request.response.statusCode = status;
        await request.response.close();
      });
    });

    tearDown(() => collector.close(force: true));

    RpcLogger logger({void Function(Object, StackTrace)? onExportError}) =>
        RpcLogger(
          exporters: [
            RpcOtlpHttpExporter(
              endpoint: Uri.parse('http://127.0.0.1:${collector.port}'),
            ),
          ],
          onExportError: onExportError,
        );

    test('When records are flushed then the worker exports them', () async {
      final background = logger();

      background.logger('job').info('job.done', attributes: {'job.id': 3});
      await background.close();

      expect(paths, ['/v1/logs']);
      expect(background.exportFailures, 0);
    });

    test(
      'When the worker export fails then the failure is reported here',
      () async {
        status = HttpStatus.badGateway;
        final failures = <Object>[];
        final background = logger(
          onExportError: (error, _) => failures.add(error),
        );

        background.logger('job').info('job.done');
        await background.close();

        expect(background.exportFailures, 1);
        expect(failures.single, isA<RpcExportFailure>());
        expect('${failures.single}', contains('502'));
      },
    );

    test('When the collector is down for a moment then the batch arrives '
        'later and other exports are not held up', () async {
      status = HttpStatus.serviceUnavailable;
      final healthy = MemoryExporter();
      for (final background in [true, false]) {
        paths.clear();
        final logger = RpcLogger(
          backgroundExport: background,
          exportRetry: const RetryPolicy(
            initialDelay: Duration(milliseconds: 50),
          ),
          exporters: [
            RpcOtlpHttpExporter(
              endpoint: Uri.parse('http://127.0.0.1:${collector.port}'),
            ),
            if (!background) healthy,
          ],
        );
        status = HttpStatus.serviceUnavailable;
        logger.logger('job').info('job.done');
        await logger.flush();
        expect(paths, ['/v1/logs']);
        expect(healthy.logs, hasLength(background ? 0 : 1));

        status = HttpStatus.ok;
        while (paths.length < 2) {
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
        await logger.close();

        expect(paths, hasLength(2));
        expect(logger.exportFailures, 0);
      }
    });

    test('When a record holds values other isolates cannot receive then it is still exported', () async {
      final background = logger();

      background
          .logger('job')
          .error(
            'job.failed',
            attributes: {'job.handle': Object()},
            error: StateError('boom'),
            stackTrace: StackTrace.current,
          );
      await background.close();

      expect(paths, ['/v1/logs']);
      expect(background.exportFailures, 0);
    });
  });

  group('Given an exporter with a fault outside its future', () {
    for (final (name, exporter, message) in [
      ('leaves an error uncaught', _UncaughtExporter(), 'uncaught'),
      ('exits its isolate', _ExitingExporter(), 'isolate stopped'),
    ]) {
      test('When it $name Then the failure is reported and closing '
          'completes', () async {
        final failures = <Object>[];
        final logger = RpcLogger(
          exporters: [exporter],
          onExportError: (error, _) => failures.add(error),
        );

        logger.emit(record('first'));
        await logger.flush().timeout(const Duration(seconds: 5));
        logger.emit(record('second'));
        await logger.close().timeout(const Duration(seconds: 5));

        expect(failures, isNotEmpty);
        expect('${failures.first}', contains(message));
      });
    }
  });

  test('Given an onExportError that throws When an export fails Then closing '
      'completes', () async {
    for (final background in [true, false]) {
      final logger = RpcLogger(
        exporters: [FailingExporter()],
        backgroundExport: background,
        onExportError: (_, _) => throw StateError('hook failed'),
      );

      logger.emit(record('one'));
      await logger.close().timeout(const Duration(seconds: 5));

      expect(logger.exportFailures, 1);
    }
  });

  group('Given an exporter that cannot move to another isolate', () {
    test('When records are flushed then it exports in this isolate', () async {
      final controller = StreamController<List<int>>();
      final written = controller.stream.transform(utf8.decoder).join();
      final sink = IOSink(controller.sink);
      final logger = RpcLogger(
        exporters: [RpcConsoleExporter.json(sink: sink)],
      );

      logger.emit(record('local'));
      await logger.close();
      await sink.close();

      expect(
        jsonDecode((await written).trim()),
        containsPair('message', 'local'),
      );
    });
  });
}

final class _UncaughtExporter implements RpcTelemetryExporter {
  @override
  Future<void> export(RpcTelemetryBatch batch) async {
    unawaited(Future.error(StateError('uncaught')));
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }

  @override
  Future<void> shutdown() async {}
}

final class _ExitingExporter implements RpcTelemetryExporter {
  @override
  Future<void> export(RpcTelemetryBatch batch) async => Isolate.exit();

  @override
  Future<void> shutdown() async {}
}
