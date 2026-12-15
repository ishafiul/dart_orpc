import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:test/test.dart';

final _metadata = RpcAppMetadata(
  procedures: ProcedureMetadataRegistry(const [
    ProcedureMetadata(
      rpcMethod: 'catalog.search',
      controllerNamespace: 'catalog',
      methodName: 'search',
      outputTypeCode: 'void',
    ),
  ]),
  dtoSchemas: DtoSchemaRegistry(const []),
);

void main() {
  group('Given a context with app metadata bound', () {
    test('When it is read Then the bound metadata is returned', () {
      final context = RpcContext(
        headers: const {},
        bindings: const RpcContextBindings.empty().withValue(
          rpcAppMetadataKey,
          _metadata,
        ),
      );

      expect(context.appMetadata, same(_metadata));
      expect(context.appMetadata.procedures.methods, ['catalog.search']);
    });
  });

  group('Given a context without app metadata', () {
    test('When it is read Then a StateError says how to bind it', () {
      final context = RpcContext(headers: const {});

      expect(
        () => context.appMetadata,
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            contains('rpcAppMetadataKey'),
          ),
        ),
      );
    });
  });
}
