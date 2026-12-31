import 'dart:io';

import 'package:dart_orpc/dart_orpc.dart';
import 'package:test/test.dart';

void main() {
  test('When reading mapped values then types and defaults are resolved', () {
    final env = EnvReader.fromMap({
      'SECRET': ' value ',
      'SECONDS': '60',
      'PORT': '4000',
    });

    expect(env.requiredString('SECRET'), 'value');
    expect(env.required('SECRET'), 'value');
    expect(env.string('NAME', fallback: 'app'), 'app');
    expect(env.positiveInt('SECONDS', fallback: 30), 60);
    expect(
      env.duration('SECONDS', fallback: const Duration(seconds: 30)),
      const Duration(seconds: 60),
    );
    expect(env.port('PORT', fallback: 3000), 4000);
  });

  test('When a duration is not set then its fallback is returned as it is', () {
    final env = EnvReader.fromMap({'BLANK': ' '});

    for (final fallback in const [
      Duration.zero,
      Duration(milliseconds: 500),
      Duration(milliseconds: 1500),
    ]) {
      expect(env.duration('MISSING', fallback: fallback), fallback);
      expect(env.duration('BLANK', fallback: fallback), fallback);
    }
  });

  test(
    'When values are missing or invalid then descriptive errors surface',
    () {
      final env = EnvReader.fromMap({'SECONDS': 'invalid', 'PORT': '70000'});

      expect(() => env.requiredString('SECRET'), throwsA(isA<StateError>()));
      expect(() => env.required('SECRET'), throwsA(isA<StateError>()));
      expect(
        () => env.positiveInt('SECONDS', fallback: 30),
        throwsA(isA<StateError>()),
      );
      expect(
        () => env.port('PORT', fallback: 3000),
        throwsA(isA<StateError>()),
      );
      expect(
        () => env.duration('SECONDS', fallback: const Duration(seconds: 30)),
        throwsA(isA<StateError>()),
      );
    },
  );

  test('When reading an optional URI then unset is null, valid parses and invalid fails', () {
    final env = EnvReader.fromMap({
      'OTLP': ' http://collector:4318 ',
      'RELATIVE': 'collector:4318/path',
      'FTP': 'ftp://collector',
    });

    expect(env.optionalUri('MISSING'), isNull);
    expect(env.optionalUri('OTLP'), Uri.parse('http://collector:4318'));
    expect(() => env.optionalUri('RELATIVE'), throwsA(isA<StateError>()));
    expect(() => env.optionalUri('FTP'), throwsA(isA<StateError>()));
  });

  test('When reading an optional string then unset and blank are null and values are trimmed', () {
    final env = EnvReader.fromMap({'NAME': ' app ', 'BLANK': '  '});

    expect(env.optionalString('MISSING'), isNull);
    expect(env.optionalString('BLANK'), isNull);
    expect(env.optionalString('NAME'), 'app');
  });

  group('Given a boolean setting', () {
    bool read(String value, {bool fallback = false}) =>
        EnvReader.fromMap({'FLAG': value}).boolean('FLAG', fallback: fallback);

    test('When it is unset or blank then the fallback is used', () {
      final env = EnvReader.fromMap({});

      expect(env.boolean('FLAG', fallback: true), isTrue);
      expect(env.boolean('FLAG', fallback: false), isFalse);
      expect(read('  ', fallback: true), isTrue);
    });

    for (final value in ['true', 'TRUE', ' 1 ', 'yes', 'On']) {
      test('When it is "$value" then it is true', () {
        expect(read(value), isTrue);
      });
    }

    for (final value in ['false', 'False', '0', 'no', ' OFF ']) {
      test('When it is "$value" then it is false', () {
        expect(read(value, fallback: true), isFalse);
      });
    }

    test('When it is anything else then it fails and names the setting', () {
      expect(
        () => read('ture', fallback: true),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            startsWith('FLAG must be a boolean'),
          ),
        ),
      );
    });
  });

  group('Given EnvReader.load', () {
    late Directory directory;
    late _Capture capture;
    late RpcLogger logger;

    setUp(() {
      directory = Directory.systemTemp.createTempSync('dart-orpc-env');
      capture = _Capture();
      logger = RpcLogger(
        backgroundExport: false,
        minSeverity: RpcLogSeverity.debug,
        exporters: [capture],
      );
    });

    tearDown(() => directory.deleteSync(recursive: true));

    test('When the file is missing then it logs env.file_missing and still reads the process environment', () async {
      final path = '${directory.path}/.env';

      final env = logger.run(() => EnvReader.load(path: path));
      await logger.close();

      expect(env.string('PATH', fallback: ''), isNotEmpty);
      expect(capture.logs.single.message, 'env.file_missing');
      expect(capture.logs.single.severity, RpcLogSeverity.info);
      expect(capture.logs.single.attributes, {'env.file': path});
    });

    test('When the file exists then its values are read and the load is logged at debug level', () async {
      final file = File('${directory.path}/.env')
        ..writeAsStringSync('APP_NAME=from-file\n');

      final env = logger.run(() => EnvReader.load(path: file.path));
      await logger.close();

      expect(env.string('APP_NAME', fallback: 'missing'), 'from-file');
      expect(capture.logs.single.message, 'env.file_loaded');
      expect(capture.logs.single.severity, RpcLogSeverity.debug);
    });
  });
}

final class _Capture implements RpcTelemetryExporter {
  final List<RpcLogRecord> logs = [];

  @override
  Future<void> export(RpcTelemetryBatch batch) async => logs.addAll(batch.logs);

  @override
  Future<void> shutdown() async {}
}
