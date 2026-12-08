import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:test/test.dart';

final class _NotFound implements Exception {
  const _NotFound(this.message);

  final String message;
}

RpcException? _mapError(Object error, StackTrace stackTrace) => switch (error) {
  _NotFound(:final message) => RpcException.notFound(message),
  _ => null,
};

void main() {
  final stack = StackTrace.current;

  group('Given toRpcException', () {
    test('When the error is an RpcException Then it is kept as is', () {
      final error = RpcException.conflict('Taken.');

      expect(toRpcException(error, stack, mapError: _mapError), same(error));
    });

    test('When the mapper knows the error Then its exception is used', () {
      final mapped = toRpcException(
        const _NotFound('No such todo.'),
        stack,
        mapError: _mapError,
      );

      expect(mapped.code, RpcErrorCode.notFound);
      expect(mapped.message, 'No such todo.');
    });

    test('When the mapper returns null Then it is an internal error', () {
      final mapped = toRpcException(
        StateError('x'),
        stack,
        mapError: _mapError,
      );

      expect(mapped.code, RpcErrorCode.internalError);
    });

    test('When there is no mapper Then it is an internal error', () {
      expect(
        toRpcException(const _NotFound('x'), stack).code,
        RpcErrorCode.internalError,
      );
    });

    test('When the mapper throws Then it is an internal error', () {
      final mapped = toRpcException(
        const _NotFound('x'),
        stack,
        mapError: (_, _) => throw StateError('broken mapper'),
      );

      expect(mapped.code, RpcErrorCode.internalError);
      expect(mapped.message, isNot(contains('broken mapper')));
    });
  });
}
