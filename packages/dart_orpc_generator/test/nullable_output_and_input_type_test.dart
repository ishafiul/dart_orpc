import 'package:test/test.dart';

import 'support/generator_test_harness.dart';

void main() {
  group('Given procedures with nullable DTO outputs', () {
    late GeneratorBuilderRun run;

    setUpAll(() async {
      run = await runModuleBuilder(
        _source('''
  @RpcMethod(path: RestMapping.get('/plain'))
  Future<PlainDto?> plain() async => null;

  @RpcMethod(path: RestMapping.get('/checked'))
  CheckedDto? checked() => null;

  @RpcMethod()
  Stream<CheckedDto?> watch() => const Stream.empty();

  @RpcMethod()
  CursorPage<CheckedDto>? page() => null;
'''),
      );
      expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
    });

    test('When the server encodes Then null skips the DTO conversion', () {
      final output = run.compactOutput;

      expect(
        output,
        contains(
          'encodeOutput: (output) => output == null ? null : output.toJson()',
        ),
      );
      expect(
        output,
        contains('return output == null ? null : output.toJson();'),
      );
      expect(
        output,
        contains(
          'output == null ? null : '
          'encodeRpcOutputJsonWithLuthor<CheckedDto>(output: output',
        ),
      );
      expect(
        output,
        contains(
          'output == null ? null : '
          'encodeRpcOutputJsonWithLuthor<CursorPage<CheckedDto>>(',
        ),
      );
      expect(output, isNot(contains('?.fromJson')));
    });

    test('When the client decodes Then null stays null', () {
      final output = run.compactOutput;

      expect(output, contains('Future<PlainDto?> plain('));
      expect(
        output,
        contains('decode: (json) => json == null ? null : PlainDto.fromJson('),
      );
      expect(
        output,
        contains(
          'decode: (json) => json == null ? null : '
          'CursorPage<CheckedDto>.fromJson(',
        ),
      );
    });

    test('When metadata is emitted Then the type code is nullable', () {
      expect(run.compactOutput, contains("outputTypeCode: 'PlainDto?'"));
    });
  });

  group('Given an input the generated code cannot carry', () {
    for (final type in [
      'List<PlainDto>',
      'List<String>',
      'Map<String, Object?>',
      'String',
      'PlainDto?',
      'CheckedDto?',
    ]) {
      test('When @RpcInput is $type Then generation fails', () async {
        final run = await runModuleBuilder(
          _source('''
  @RpcMethod()
  String take(@RpcInput() $type input) => '';
'''),
        );

        expect(run.succeeded, isFalse);
        expect(
          run.errors.join('\n'),
          contains(
            'RPC method "take" has unsupported @RpcInput type "$type". '
            'Inputs must be non-nullable DTOs',
          ),
        );
      });
    }

    test('When @Body is a list Then generation fails', () async {
      final run = await runModuleBuilder(
        _source('''
  @RpcMethod(path: RestMapping.post('/take'))
  String take(@Body() List<PlainDto> items) => '';
'''),
      );

      expect(run.succeeded, isFalse);
      expect(
        run.errors.join('\n'),
        contains('takes the list "List<PlainDto>" as @Body'),
      );
    });
  });

  test('Given @ResumableStream When its events are nullable Then generation '
      'fails', () async {
    final run = await runModuleBuilder(
      _source('''
  @RpcMethod()
  @ResumableStream(cursor: 'name')
  Stream<PlainDto?> watch() => const Stream.empty();
'''),
    );

    expect(run.succeeded, isFalse);
    expect(
      run.errors.join('\n'),
      contains('needs DTO stream events, not "PlainDto?"'),
    );
  });
}

String _source(String methods) =>
    '''
import 'package:dart_orpc/dart_orpc.dart';
import 'package:luthor/luthor.dart';

class PlainDto {
  const PlainDto({required this.name});

  factory PlainDto.fromJson(Map<String, dynamic> json) =>
      PlainDto(name: json['name'] as String);

  final String name;

  Map<String, dynamic> toJson() => {'name': name};
}

@luthor
class CheckedDto {
  const CheckedDto({required this.name});

  factory CheckedDto.fromJson(Map<String, dynamic> json) =>
      CheckedDto(name: json['name'] as String);

  final String name;

  Map<String, dynamic> toJson() => {'name': name};
}

@Module(controllers: [ItemController])
final class AppModule {
  const AppModule();
}

@Controller('item')
final class ItemController {
$methods
}
''';
