import 'package:test/test.dart';

import 'support/generator_test_harness.dart';

void main() {
  group('Given procedures that return lists', () {
    late String output;

    setUpAll(() async {
      final run = await runModuleBuilder(
        _source('''
  @RpcMethod(path: RestMapping.get('/plain'))
  Future<List<PlainDto>> plain() async => const [];

  @RpcMethod()
  Future<List<PlainDto?>?> sparse() async => null;

  @RpcMethod()
  List<CheckedDto> checked() => const [];

  @RpcMethod()
  List<CursorPage<CheckedDto>> pages() => const [];

  @RpcMethod(path: RestMapping.get('/names'))
  List<String> names() => const [];

  @RpcMethod()
  List<double>? ratios() => null;

  @RpcMethod()
  Stream<List<PlainDto>> watch() => const Stream.empty();
'''),
      );
      expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
      output = run.compactOutput;
    });

    test('When the server encodes Then each item is converted', () {
      for (final encoder in [
        '(output) => [for (final item in output) item.toJson()]',
        '(output) => output == null ? null : '
            '[for (final item in output) item == null ? null : item.toJson()]',
        '(output) => [for (final item in output) '
            'encodeRpcOutputJsonWithLuthor<CheckedDto>(output: item',
        '(output) => [for (final item in output) '
            'encodeRpcOutputJsonWithLuthor<CursorPage<CheckedDto>>('
            'output: item',
        '(output) => output,',
      ]) {
        expect(output, contains('encodeOutput: $encoder'));
      }
    });

    test('When the client decodes Then it builds a typed list', () {
      String items(String method) =>
          '[for (final item in expectJsonList(json, '
          "context: 'RPC response for \"item.$method\"')) ";

      expect(output, contains('Future<List<PlainDto>> plain('));
      expect(output, contains('Stream<List<PlainDto>> watch('));
      for (final decoder in [
        '(json) => ${items('plain')}PlainDto.fromJson(',
        '(json) => json == null ? null : ${items('sparse')}'
            'item == null ? null : PlainDto.fromJson(',
        '(json) => ${items('pages')}CursorPage<CheckedDto>.fromJson(',
        '(json) => ${items('names')}item as String]',
        '(json) => json == null ? null : ${items('ratios')}'
            '(item as num).toDouble()]',
      ]) {
        expect(output, contains('decode: $decoder'));
      }
    });

    test('When metadata is emitted Then the type code names the list', () {
      expect(output, contains("outputTypeCode: 'List<PlainDto>'"));
      expect(output, contains("outputTypeCode: 'List<double>?'"));
    });
  });

  for (final type in [
    'List<List<String>>',
    'List<Object?>',
    'List<DateTime>',
  ]) {
    test('Given a procedure that returns $type When it is generated Then the '
        'error names what is supported', () async {
      final run = await runModuleBuilder(
        _source('''
  @RpcMethod()
  $type take() => throw UnimplementedError();
'''),
      );

      expect(run.succeeded, isFalse);
      expect(
        run.errors.join('\n'),
        allOf(contains('"$type"'), contains('lists of JSON-native values')),
      );
    });
  }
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
