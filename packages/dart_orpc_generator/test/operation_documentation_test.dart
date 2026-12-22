import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:test/test.dart';

import 'support/generator_test_harness.dart';

void main() {
  group('Given a method with a summary, a deprecation and examples', () {
    late GeneratorBuilderRun run;

    setUpAll(() async {
      run = await runModuleBuilder(
        _source('''
  @Deprecated("Use order.place; it's faster")
  @RpcMethod(
    summary: 'Buy an item',
    examples: [
      RpcExample(
        'one',
        summary: 'A single item',
        input: {'sku': 'A-1', 'note': null, 'tags': ['a', 2, true]},
        output: 1,
      ),
      RpcExample('empty', output: 0),
    ],
  )
  int buy(@RpcInput() OrderDto input) => 1;

  @RpcMethod()
  void clear() {}
'''),
      );
    });

    test('When the builder runs Then it succeeds with valid Dart', () {
      expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
      expect(parseString(content: run.generatedOutput).errors, isEmpty);
    });

    test('When the builder runs Then the metadata carries them', () {
      expect(
        run.compactOutput,
        contains(
          "summary: 'Buy an item', "
          r"deprecation: 'Use order.place; it\'s faster', "
          "examples: [ProcedureExampleMetadata('one', "
          "summary: 'A single item', "
          "input: { 'sku': 'A-1', 'note': null, 'tags': ['a', 2, true]}, "
          "output: 1), ProcedureExampleMetadata('empty', output: 0)]",
        ),
      );
    });

    test('When the builder runs Then the client method is deprecated', () {
      expect(
        run.compactOutput,
        contains(
          r"@Deprecated('Use order.place; it\'s faster') "
          'Future<int> buy(OrderDto input)',
        ),
      );
    });

    test('When a method has none Then its metadata and client say so', () {
      expect(
        run.compactOutput,
        contains("methodName: 'clear', outputTypeCode: 'void')"),
      );
      expect('@Deprecated('.allMatches(run.compactOutput), hasLength(1));
    });
  });

  group('Given an invalid example', () {
    for (final (name, examples, message) in [
      (
        'a value that is not JSON',
        "[RpcExample('a', output: Duration.zero)]",
        'with a value that is not JSON-like.',
      ),
      (
        'a map with other keys',
        "[RpcExample('a', output: {1: 2})]",
        'with a non-string map key.',
      ),
      (
        'the name of another',
        "[RpcExample('a'), RpcExample('a')]",
        'with a name another of its examples has.',
      ),
      (
        'an input the method does not take',
        "[RpcExample('a', input: {'id': 1})]",
        'with an input, but it takes none.',
      ),
      (
        'an output the method does not return',
        "[RpcExample('a', output: 1)]",
        'with an output, but it returns none.',
      ),
    ]) {
      test('When it has $name Then the build fails', () async {
        final run = await runModuleBuilder(
          _source('''
  @RpcMethod(examples: $examples)
  void call(RpcContext context) {}
'''),
        );

        expect(run.succeeded, isFalse);
        expect(
          run.errors.join('\n'),
          contains('RPC method "call" declares the example "a" $message'),
        );
      });
    }
  });
}

String _source(String methods) =>
    '''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';

@Module(controllers: [OrderController])
final class AppModule {
  const AppModule();
}

@Controller('order')
final class OrderController {
$methods
}

final class OrderDto {
  const OrderDto({required this.sku});

  factory OrderDto.fromJson(Map<String, Object?> json) =>
      OrderDto(sku: json['sku']! as String);

  final String sku;

  Map<String, Object?> toJson() => {'sku': sku};
}
''';
