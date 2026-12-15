import 'package:test/test.dart';

import 'support/generator_test_harness.dart';

void main() {
  group('Given a procedure that takes @RpcInput() Stream<T>', () {
    test(
      'When it returns a Future Then a client-stream procedure is generated',
      () async {
        final run = await runModuleBuilder(
          _source(
            'Future<TotalDto> sum(RpcContext context, @RpcInput() Stream<ReadingDto> readings)',
          ),
        );

        expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
        final output = run.compactOutput;
        expect(output, contains('kind: RpcProcedureKind.clientStream,'));
        expect(output, contains("inputTypeCode: 'ReadingDto',"));
        expect(
          output,
          contains('RpcClientStreamProcedure<ReadingDto, TotalDto>('),
        );
        expect(
          output,
          contains('container.sensorsController.sum(context, input)'),
        );
        expect(
          output,
          contains(
            'Future<TotalDto> sum(Stream<ReadingDto> readings, {',
          ),
        );
        expect(
          output,
          contains(
            "RpcInputStreamCaller(_transports.requireInputStreaming('sensors.sum')).clientStream<TotalDto>(",
          ),
        );
        expect(
          output,
          contains('inputs: readings.map((input) => input.toJson())'),
        );
      },
    );

    test(
      'When it returns a Stream Then a bidirectional procedure is generated',
      () async {
        final run = await runModuleBuilder(
          _source(
            'Stream<TotalDto> running(@RpcInput() Stream<ReadingDto> readings)',
          ),
        );

        expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
        final output = run.compactOutput;
        expect(output, contains('kind: RpcProcedureKind.bidiStream,'));
        expect(
          output,
          contains('RpcBidiStreamProcedure<ReadingDto, TotalDto>('),
        );
        expect(
          output,
          contains(
            'Stream<TotalDto> running(Stream<ReadingDto> readings, {',
          ),
        );
        expect(output, contains('.bidiStream<TotalDto>('));
      },
    );

    test('When a client stream returns void Then the client method returns Future<void>', () async {
      final run = await runModuleBuilder(
        _source('Future<void> record(@RpcInput() Stream<ReadingDto> readings)'),
      );

      expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
      final output = run.compactOutput;
      expect(output, contains('RpcClientStreamProcedure<ReadingDto, Null>('));
      expect(
        output,
        contains(
          'Future<void> record(Stream<ReadingDto> readings, {',
        ),
      );
      expect(output, contains('.clientStream<Null>('));
      expect(output, contains('decode: (_) => null)'));
    });

    test(
      'When the input DTO uses Luthor Then each input is validated with it',
      () async {
        final run = await runModuleBuilder(
          _source(
            'Future<TotalDto> sum(@RpcInput() Stream<CheckedReadingDto> readings)',
          ),
        );

        expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
        expect(
          run.compactOutput,
          contains(
            'decodeRpcInputWithLuthor<CheckedReadingDto>(rawInput: rawInput, method: \'sensors.sum\', validate: \$CheckedReadingDtoValidate)',
          ),
        );
      },
    );
  });

  group('Given invalid streamed-input procedures', () {
    for (final (name, signature, message) in [
      (
        'a REST mapping',
        "@RpcMethod(path: RestMapping.post('/sum')) Future<TotalDto> sum(@RpcInput() Stream<ReadingDto> readings)",
        'which only WebSocket RPC carries. Remove RpcMethod(path: ...)',
      ),
      (
        'a resumable stream',
        "@ResumableStream(cursor: 'total') Stream<TotalDto> running(@RpcInput() Stream<ReadingDto> readings)",
        'so it cannot be a @ResumableStream',
      ),
      (
        'a nested stream',
        'Future<TotalDto> sum(@RpcInput() Stream<Stream<ReadingDto>> readings)',
        'may not take a nested Stream<Stream<T>>.',
      ),
      (
        'a nullable stream',
        'Future<TotalDto> sum(@RpcInput() Stream<ReadingDto>? readings)',
        'must take a non-nullable Stream<T> with one input type.',
      ),
      (
        'scalar inputs',
        'Future<TotalDto> sum(@RpcInput() Stream<int> readings)',
        '"int" is not a non-nullable DTO',
      ),
      (
        'nullable inputs',
        'Future<TotalDto> sum(@RpcInput() Stream<ReadingDto?> readings)',
        '"ReadingDto?" is not a non-nullable DTO',
      ),
      (
        'file inputs',
        'Future<TotalDto> sum(@RpcInput() Stream<PhotoDto> photos)',
        'so they cannot hold files.',
      ),
      (
        'another parameter',
        "Future<TotalDto> sum(@RpcInput() Stream<ReadingDto> readings, @FromHeader('x-unit') String unit)",
        'only supports an optional RpcContext',
      ),
    ]) {
      test('When it has $name Then the build fails', () async {
        final run = await runModuleBuilder(_source(signature));

        expect(run.succeeded, isFalse);
        expect(run.errors.join('\n'), contains(message));
      });
    }
  });
}

String _source(String signature) {
  final annotated = signature.contains('@RpcMethod(')
      ? signature
      : '@RpcMethod() $signature';
  return '''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:luthor/luthor.dart';

part 'example.g.dart';

@Module(controllers: [SensorsController])
final class AppModule {
  const AppModule();
}

@Controller('sensors')
final class SensorsController {
  $annotated => throw UnimplementedError();
}

final class ReadingDto {
  const ReadingDto({required this.value});

  factory ReadingDto.fromJson(Map<String, Object?> json) =>
      throw UnimplementedError();

  final int value;

  Map<String, Object?> toJson() => {'value': value};
}

@luthor
final class CheckedReadingDto {
  const CheckedReadingDto({required this.value});

  factory CheckedReadingDto.fromJson(Map<String, Object?> json) =>
      throw UnimplementedError();

  final int value;

  Map<String, Object?> toJson() => {'value': value};
}

final class PhotoDto {
  const PhotoDto({required this.file});

  factory PhotoDto.fromJson(Map<String, Object?> json) =>
      throw UnimplementedError();

  final RpcFile file;

  Map<String, Object?> toJson() => {'file': file};
}

final class TotalDto {
  const TotalDto({required this.total});

  factory TotalDto.fromJson(Map<String, Object?> json) =>
      throw UnimplementedError();

  final int total;

  Map<String, Object?> toJson() => {'total': total};
}
''';
}
