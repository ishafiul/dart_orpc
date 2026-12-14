import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:test/test.dart';

import 'support/generator_test_harness.dart';

void main() {
  group('Given an @RpcError details class', () {
    late GeneratorBuilderRun run;

    setUpAll(() async {
      run = await runModuleBuilder(_source(_orderController));
    });

    test('When the builders run Then they succeed with valid Dart', () {
      expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
      expect(parseString(content: run.generatedOutput).errors, isEmpty);
    });

    test(
      'When the part builder runs Then the mixin implements RpcErrorDetails',
      () {
        expect(
          compactDart(run.generatedFieldRefs),
          contains(
            r'mixin _$OutOfStockRpcError implements RpcErrorDetails { '
            '@override RpcErrorCode get code => '
            "const RpcErrorCode('OUT_OF_STOCK', 409); "
            '@override String get defaultMessage => '
            r"'The item\'s out of stock.'; }",
          ),
        );
      },
    );

    test(
      'When the part builder runs Then an RpcException extension decodes it',
      () {
        final output = compactDart(run.generatedFieldRefs);
        expect(
          output,
          contains(
            'extension OutOfStockRpcError on RpcException { '
            '/// The details of this `OUT_OF_STOCK` error, or `null` for '
            "/// another error or for details that don't decode. "
            'OutOfStock? get outOfStock { final details = this.details; '
            "if (code.wireName != 'OUT_OF_STOCK' || details == null) "
            'return null; try { return OutOfStock.fromJson(details); } '
            'on Object { return null; } } }',
          ),
        );
      },
    );

    test('When the module builder runs Then the metadata lists the errors', () {
      expect(
        run.compactOutput,
        contains(
          'errors: [ProcedureErrorMetadata(RpcErrorCode.notFound), '
          "ProcedureErrorMetadata(RpcErrorCode('CART_LOCKED', 423)), "
          "ProcedureErrorMetadata(RpcErrorCode('OUT_OF_STOCK', 409), "
          "detailsTypeCode: 'OutOfStock', "
          r"message: 'The item\'s out of stock.')]",
        ),
      );
    });

    test(
      'When the module builder runs Then the details class gets a schema',
      () {
        expect(
          run.compactOutput,
          contains("DtoSchemaMetadata(name: 'OutOfStock'"),
        );
      },
    );

    test(
      'When a procedure declares no errors Then its metadata has no errors',
      () {
        expect(
          run.compactOutput,
          contains(
            "rpcMethod: 'order.count', controllerNamespace: 'order', "
            "methodName: 'count', outputTypeCode: 'int')",
          ),
        );
      },
    );
  });

  group('Given an @RpcError class without the generated mixin', () {
    test('When the module builder runs Then it names the mixin to add', () async {
      final run = await runModuleBuilder(
        _source(_orderController, outOfStockHeader: 'final class OutOfStock {'),
      );

      expect(run.succeeded, isFalse);
      expect(
        run.errors.join('\n'),
        contains(
          r'does not mix in the generated _$OutOfStockRpcError. Declare it as '
          r'"class OutOfStock with _$OutOfStockRpcError".',
        ),
      );
    });
  });

  group('Given an invalid @RpcError annotation', () {
    for (final (name, annotation, message) in [
      (
        'a built-in code',
        "@RpcError('NOT_FOUND', status: 404, message: 'x')",
        'uses the built-in code "NOT_FOUND". Choose an application code, or '
            'throw RpcException(code: RpcErrorCode.notFound, ...)',
      ),
      (
        'a lower case code',
        "@RpcError('out_of_stock', status: 409, message: 'x')",
        'has code "out_of_stock"; codes are upper snake case',
      ),
      (
        'a success status',
        "@RpcError('OUT_OF_STOCK', status: 200, message: 'x')",
        'has status 200; an error status is from 400 to 599.',
      ),
      (
        'an empty message',
        "@RpcError('OUT_OF_STOCK', status: 409, message: ' ')",
        'needs a non-empty message.',
      ),
    ]) {
      test('When it has $name Then the build fails', () async {
        final run = await runModuleBuilder(
          _source(_orderController, annotation: annotation),
        );

        expect(run.succeeded, isFalse);
        expect(
          run.errors.join('\n'),
          contains('@RpcError on "OutOfStock" $message'),
        );
      });
    }
  });

  group('Given invalid RpcMethod.errors entries', () {
    for (final (name, errors, message) in [
      (
        'a class without @RpcError',
        '[String]',
        'declares "String" in errors, but it is not annotated with @RpcError.',
      ),
      (
        'a value that is not a code',
        "['OUT_OF_STOCK']",
        'declares a value of type "String" in errors. Entries are '
            'RpcErrorCode constants or classes annotated with '
            '@RpcError.',
      ),
      (
        'a built-in code with another status',
        "[RpcErrorCode('NOT_FOUND', 410)]",
        'declares the built-in code "NOT_FOUND" with status 410; it is '
            'always 404.',
      ),
      (
        'an invalid application code',
        "[RpcErrorCode('cart locked', 423)]",
        'declares the error code cart locked with status 423.',
      ),
      (
        'the same code twice',
        "[OutOfStock, RpcErrorCode('OUT_OF_STOCK', 409)]",
        'declares the error code "OUT_OF_STOCK" more than once.',
      ),
    ]) {
      test('When it has $name Then the build fails', () async {
        final run = await runModuleBuilder(
          _source('''
@Controller('order')
final class OrderController {
  @RpcMethod(errors: $errors)
  int place() => 1;
}
'''),
        );

        expect(run.succeeded, isFalse);
        expect(
          run.errors.join('\n'),
          contains('RPC method "OrderController.place" $message'),
        );
      });
    }
  });

  group('Given two procedures declaring one code differently', () {
    test('When the module builder runs Then it fails', () async {
      final run = await runModuleBuilder(
        _source('''
@Controller('order')
final class OrderController {
  @RpcMethod(errors: [OutOfStock])
  int place() => 1;

  @RpcMethod(errors: [RpcErrorCode('OUT_OF_STOCK', 410)])
  int cancel() => 1;
}
'''),
      );

      expect(run.succeeded, isFalse);
      expect(
        run.errors.join('\n'),
        contains(
          'Module "AppModule" declares the error code "OUT_OF_STOCK" as '
          'OutOfStock (status 409) in OrderController.place and as a code '
          'with status 410 in OrderController.cancel.',
        ),
      );
    });

    test(
      'When both declare the same code the same way Then it succeeds',
      () async {
        final run = await runModuleBuilder(
          _source('''
@Controller('order')
final class OrderController {
  @RpcMethod(errors: [OutOfStock, cartLocked])
  int place() => 1;

  @RpcMethod(errors: [OutOfStock, RpcErrorCode('CART_LOCKED', 423)])
  int cancel() => 1;
}
'''),
        );

        expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
      },
    );
  });
}

const _orderController = '''
@Controller('order')
final class OrderController {
  @RpcMethod(
    path: RestMapping.post('/orders'),
    errors: [RpcErrorCode.notFound, cartLocked, OutOfStock],
  )
  int place() => 1;

  @RpcMethod()
  int count() => 0;
}
''';

String _source(
  String controller, {
  String annotation = "@RpcError('OUT_OF_STOCK', status: 409, message: \"The item's out of stock.\")",
  String outOfStockHeader =
      r'final class OutOfStock with _$OutOfStockRpcError {',
}) =>
    '''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';

part 'example.g.dart';

const cartLocked = RpcErrorCode('CART_LOCKED', 423);

@Module(controllers: [OrderController])
final class AppModule {
  const AppModule();
}

$controller

$annotation
$outOfStockHeader
  const OutOfStock({required this.sku, required this.available});

  factory OutOfStock.fromJson(Map<String, Object?> json) => OutOfStock(
    sku: json['sku']! as String,
    available: json['available']! as int,
  );

  final String sku;
  final int available;

  Map<String, Object?> toJson() => {'sku': sku, 'available': available};
}
''';
