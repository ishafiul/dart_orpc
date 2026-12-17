import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:test/test.dart';

const _cartLocked = RpcErrorCode('CART_LOCKED', 423);

final class _OutOfStock implements RpcErrorDetails {
  const _OutOfStock(this.sku);

  final String sku;

  @override
  RpcErrorCode get code => const RpcErrorCode('OUT_OF_STOCK', 409);

  @override
  String get defaultMessage => 'The item is out of stock.';

  @override
  JsonObject toJson() => {'sku': sku};
}

void main() {
  group('Given the built-in error codes', () {
    test('When listed Then every code is built in, once', () {
      expect(RpcErrorCode.builtIn, hasLength(15));
      expect(
        RpcErrorCode.builtIn.map((code) => code.wireName).toSet(),
        hasLength(15),
      );
      expect(RpcErrorCode.builtIn.every((code) => code.isBuiltIn), isTrue);
    });

    test('When a built-in code is checked as custom Then it is invalid', () {
      expect(RpcErrorCode.notFound.isValidCustom, isFalse);
    });

    test('When METHOD_NOT_ALLOWED is decoded Then it is the 405 code', () {
      expect(RpcErrorCode.methodNotAllowed.statusCode, 405);
      expect(
        RpcErrorCode.tryFromWire('METHOD_NOT_ALLOWED'),
        same(RpcErrorCode.methodNotAllowed),
      );
    });
  });

  group('Given an application error code', () {
    test('When inspected Then it keeps its wire name and status', () {
      expect(_cartLocked.wireName, 'CART_LOCKED');
      expect(_cartLocked.statusCode, 423);
      expect(_cartLocked.isBuiltIn, isFalse);
      expect(_cartLocked.isValidCustom, isTrue);
      expect(_cartLocked.toString(), 'RpcErrorCode(CART_LOCKED, 423)');
    });

    test('When compared Then codes with the same wire name are equal', () {
      expect(_cartLocked, const RpcErrorCode('CART_LOCKED', 500));
      expect(
        _cartLocked.hashCode,
        const RpcErrorCode('CART_LOCKED', 500).hashCode,
      );
      expect(_cartLocked, isNot(const RpcErrorCode('CART_FULL', 423)));
    });

    test('When it reuses a built-in name Then it equals the built-in code', () {
      expect(const RpcErrorCode('NOT_FOUND', 404), RpcErrorCode.notFound);
      expect(const RpcErrorCode('NOT_FOUND', 410).isValidCustom, isFalse);
    });

    for (final (name, code) in [
      ('a lower case name', const RpcErrorCode('cart_locked', 423)),
      ('a name with a trailing underscore', const RpcErrorCode('CART_', 423)),
      ('a name with a leading digit', const RpcErrorCode('1_CART', 423)),
      ('an empty name', const RpcErrorCode('', 423)),
      ('a success status', const RpcErrorCode('CART_LOCKED', 200)),
      ('a status above 599', const RpcErrorCode('CART_LOCKED', 600)),
    ]) {
      test('When it has $name Then it is not a valid custom code', () {
        expect(code.isValidCustom, isFalse);
      });
    }
  });

  group('Given a wire name a client received', () {
    test('When it is built in Then tryFromWire returns the built-in code', () {
      final code = RpcErrorCode.tryFromWire('CONFLICT', statusCode: 418);

      expect(code, same(RpcErrorCode.conflict));
      expect(code!.statusCode, 409);
    });

    test(
      'When it is an application code Then tryFromWire keeps the HTTP status',
      () {
        final code = RpcErrorCode.tryFromWire('CART_LOCKED', statusCode: 423);

        expect(code, _cartLocked);
        expect(code!.statusCode, 423);
      },
    );

    test(
      'When the transport has no error status Then tryFromWire uses 500',
      () {
        expect(RpcErrorCode.tryFromWire('CART_LOCKED')!.statusCode, 500);
        expect(
          RpcErrorCode.tryFromWire('CART_LOCKED', statusCode: 200)!.statusCode,
          500,
        );
      },
    );

    test('When it is not upper snake case Then tryFromWire returns null', () {
      expect(RpcErrorCode.tryFromWire('cart locked'), isNull);
      expect(RpcErrorCode.tryParseWireName('CART_LOCKED'), isNull);
    });
  });

  group('Given typed error details', () {
    test('When thrown with withDetails Then the exception carries their code, '
        'default message and JSON', () {
      final exception = RpcException.withDetails(const _OutOfStock('A1'));

      expect(exception.code.wireName, 'OUT_OF_STOCK');
      expect(exception.statusCode, 409);
      expect(exception.message, 'The item is out of stock.');
      expect(exception.details, {'sku': 'A1'});
      expect(exception.diagnostic, isNull);
    });

    test(
      'When withDetails is given a message and diagnostic Then they are used',
      () {
        final exception = RpcException.withDetails(
          const _OutOfStock('A1'),
          message: 'Only 2 left.',
          diagnostic: 'warehouse 3',
        );

        expect(exception.message, 'Only 2 left.');
        expect(exception.diagnostic, 'warehouse 3');
      },
    );

    test('When encoded Then the envelope has the application code', () {
      final encoding = encodeRpcError(
        RpcException.withDetails(const _OutOfStock('A1')),
      );

      expect(encoding.json, {
        'error': {
          'code': 'OUT_OF_STOCK',
          'message': 'The item is out of stock.',
          'details': {'sku': 'A1'},
        },
      });
    });
  });
}
