import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:test/test.dart';

void main() {
  group('RpcProcedureRegistry', () {
    test('dispatches a registered procedure', () async {
      final registry = RpcProcedureRegistry([
        RpcProcedure<JsonObject, JsonObject>(
          method: 'user.getById',
          metadata: const ProcedureMetadata(
            rpcMethod: 'user.getById',
            controllerNamespace: 'user',
            methodName: 'getById',
            outputTypeCode: 'dynamic',
          ),
          decodeInput: (rawInput) =>
              expectJsonObject(rawInput, context: 'get user input'),
          encodeOutput: (output) => output,
          handler: (_, input) async {
            return {'id': input['id'], 'name': 'Ada Lovelace'};
          },
        ),
      ]);

      final response = await registry.dispatch(
        RpcContext(headers: const {}),
        const RpcRequest(method: 'user.getById', input: {'id': '123'}),
      );

      expect(response, {'id': '123', 'name': 'Ada Lovelace'});
      expect(registry.methods, ['user.getById']);
      expect(registry.procedures.single.kind, RpcProcedureKind.unary);
    });

    test('throws not found for an unknown procedure', () async {
      final registry = RpcProcedureRegistry(const []);

      await expectLater(
        () => registry.dispatch(
          RpcContext(headers: const {}),
          const RpcRequest(method: 'user.missing'),
        ),
        throwsA(
          isA<RpcException>()
              .having((error) => error.code, 'code', RpcErrorCode.notFound)
              .having(
                (error) => error.message,
                'message',
                'No RPC procedure registered for "user.missing".',
              ),
        ),
      );
    });

    test('binds HTTP headers into RPC input before DTO decoding', () async {
      final registry = RpcProcedureRegistry([
        RpcProcedure<JsonObject, String>(
          method: 'tenant.read',
          metadata: const ProcedureMetadata(
            rpcMethod: 'tenant.read',
            controllerNamespace: 'tenant',
            methodName: 'read',
            outputTypeCode: 'String',
            parameters: [
              ProcedureParameterMetadata(
                parameterName: 'tenantId',
                wireName: 'x-tenant-id',
                source: ProcedureParameterSourceKind.header,
                typeCode: 'String',
              ),
            ],
          ),
          decodeInput: (rawInput) =>
              expectJsonObject(rawInput, context: 'tenant input'),
          encodeOutput: (output) => output,
          handler: (_, input) => input['tenantId'] as String,
        ),
      ]);

      final response = await registry.dispatch(
        RpcContext(headers: const {'X-Tenant-Id': 'tenant-1'}),
        const RpcRequest(method: 'tenant.read', input: {}),
      );

      expect(response, 'tenant-1');
    });

    group('header binding mode', () {
      RpcProcedureRegistry tenantRegistry() => RpcProcedureRegistry([
        RpcProcedure<JsonObject, String>(
          method: 'tenant.read',
          metadata: const ProcedureMetadata(
            rpcMethod: 'tenant.read',
            controllerNamespace: 'tenant',
            methodName: 'read',
            outputTypeCode: 'String',
            parameters: [
              ProcedureParameterMetadata(
                parameterName: 'tenantId',
                wireName: 'x-tenant-id',
                source: ProcedureParameterSourceKind.header,
                typeCode: 'String',
              ),
            ],
          ),
          decodeInput: (rawInput) =>
              expectJsonObject(rawInput, context: 'tenant input'),
          encodeOutput: (output) => output,
          handler: (_, input) => input['tenantId'] as String,
        ),
      ]);

      test('overrideInput (the default) lets a header win over a field the '
          'input already carries', () async {
        final response = await tenantRegistry().dispatchUnary(
          RpcContext(headers: const {'X-Tenant-Id': 'from-header'}),
          const RpcRequest(
            method: 'tenant.read',
            input: {'tenantId': 'from-body'},
          ),
        );

        expect(response, 'from-header');
      });

      test('fillAbsent keeps a field the caller set and ignores the '
          'header', () async {
        final response = await tenantRegistry().dispatchUnary(
          RpcContext(headers: const {'X-Tenant-Id': 'from-header'}),
          const RpcRequest(
            method: 'tenant.read',
            input: {'tenantId': 'explicit'},
          ),
          headers: HeaderBindingMode.fillAbsent,
        );

        expect(response, 'explicit');
      });

      test('fillAbsent still fills a field the caller omitted from the '
          'header', () async {
        final response = await tenantRegistry().dispatchUnary(
          RpcContext(headers: const {'X-Tenant-Id': 'from-header'}),
          const RpcRequest(method: 'tenant.read', input: {}),
          headers: HeaderBindingMode.fillAbsent,
        );

        expect(response, 'from-header');
      });
    });

    group('decodes a header into the JSON type of its field', () {
      Future<Object?> bound(
        String text, {
        required String typeCode,
        DtoFieldType? valueType,
      }) {
        final registry = RpcProcedureRegistry([
          RpcProcedure<JsonObject, Object?>(
            method: 'page.read',
            metadata: ProcedureMetadata(
              rpcMethod: 'page.read',
              controllerNamespace: 'page',
              methodName: 'read',
              outputTypeCode: 'Object?',
              parameters: [
                ProcedureParameterMetadata(
                  parameterName: 'value',
                  wireName: 'x-value',
                  source: ProcedureParameterSourceKind.header,
                  typeCode: typeCode,
                  valueType: valueType,
                ),
              ],
            ),
            decodeInput: (rawInput) =>
                expectJsonObject(rawInput, context: 'page input'),
            encodeOutput: (output) => output,
            handler: (_, input) => input['value'],
          ),
        ]);
        return registry.dispatch(
          RpcContext(headers: {'x-value': text}),
          const RpcRequest(method: 'page.read', input: {}),
        );
      }

      test('numbers and booleans', () async {
        expect(await bound('42', typeCode: 'int'), 42);
        expect(await bound('-7', typeCode: 'int?'), -7);
        expect(await bound('1.5e1', typeCode: 'double'), 15.0);
        expect(await bound('TRUE', typeCode: 'bool'), isTrue);
        expect(await bound('0', typeCode: 'bool'), isFalse);
      });

      test('an enum, by its JSON value', () async {
        const level = DtoEnumType([1, 2]);
        expect(await bound('2', typeCode: 'Level', valueType: level), 2);
        expect(await bound('3', typeCode: 'Level', valueType: level), '3');
      });

      test('and leaves other text for the DTO to reject', () async {
        expect(await bound('0x10', typeCode: 'int'), '0x10');
        expect(await bound('NaN', typeCode: 'double'), 'NaN');
        expect(await bound('1e999', typeCode: 'double'), '1e999');
        expect(await bound('yes', typeCode: 'bool'), 'yes');
        expect(await bound('42', typeCode: 'String'), '42');
      });
    });

    test('throws not found when an unknown stream is dispatched', () {
      final registry = RpcProcedureRegistry(const []);

      expect(
        registry.dispatchStream(
          RpcContext(headers: const {}),
          const RpcRequest(method: 'user.missing'),
        ),
        emitsError(
          isA<RpcException>().having(
            (error) => error.code,
            'code',
            RpcErrorCode.notFound,
          ),
        ),
      );
    });

    test('throws when duplicate methods are registered', () {
      RpcProcedure<JsonObject, JsonObject> buildProcedure() {
        return RpcProcedure<JsonObject, JsonObject>(
          method: 'user.getById',
          metadata: const ProcedureMetadata(
            rpcMethod: 'user.getById',
            controllerNamespace: 'user',
            methodName: 'getById',
            outputTypeCode: 'dynamic',
          ),
          decodeInput: (rawInput) =>
              expectJsonObject(rawInput, context: 'get user input'),
          encodeOutput: (output) => output,
          handler: (_, input) => input,
        );
      }

      expect(
        () => RpcProcedureRegistry([buildProcedure(), buildProcedure()]),
        throwsStateError,
      );
    });
  });
}
