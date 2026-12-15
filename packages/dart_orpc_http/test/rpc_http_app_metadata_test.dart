import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:test/test.dart';

ProcedureMetadata _metadata(String method) => ProcedureMetadata(
  rpcMethod: method,
  controllerNamespace: method.split('.').first,
  methodName: method.split('.').last,
  outputTypeCode: 'JsonObject',
  description: 'The $method procedure.',
);

/// Lists what the serving app offers, as an LLM tool host would.
final _listTools = RpcUnaryProcedure<Object?, Object?>(
  method: 'agent.tools',
  metadata: _metadata('agent.tools'),
  decodeInput: (raw) => raw,
  encodeOutput: (output) => output,
  handler: (context, _) => {
    'methods': context.appMetadata.procedures.methods.toList(),
    'schemas': context.appMetadata.dtoSchemas.names.toList(),
  },
);

/// Reaches the metadata through a nested in-process call.
final _nested = RpcUnaryProcedure<Object?, Object?>(
  method: 'agent.nested',
  metadata: _metadata('agent.nested'),
  decodeInput: (raw) => raw,
  encodeOutput: (output) => output,
  handler: (context, _) => context.invoke('agent.tools'),
);

final _appMetadata = RpcAppMetadata(
  procedures: ProcedureMetadataRegistry([
    _metadata('agent.tools'),
    _metadata('agent.nested'),
  ]),
  dtoSchemas: DtoSchemaRegistry(const [
    DtoSchemaMetadata(
      name: 'SearchDto',
      fields: [DtoFieldMetadata(wireName: 'query', type: DtoStringType())],
    ),
  ]),
);

RpcHttpApp _app({RpcAppMetadata? appMetadata}) => RpcHttpApp(
  procedures: RpcProcedureRegistry([_listTools, _nested]),
  appMetadata: appMetadata,
);

void main() {
  group('Given an RpcHttpApp with app metadata', () {
    late RpcHttpApp app;

    setUp(() => app = _app(appMetadata: _appMetadata));
    tearDown(() => app.close());

    test('When a handler reads it Then it sees what the app serves', () async {
      final output = await app.invoke('agent.tools');

      expect(output, {
        'methods': ['agent.tools', 'agent.nested'],
        'schemas': ['SearchDto'],
      });
    });

    test(
      'When a nested in-process call reads it Then it is bound there too',
      () async {
        final output = await app.invoke('agent.nested');

        expect((output! as Map)['methods'], ['agent.tools', 'agent.nested']);
      },
    );

    test('When invoke binds another value Then that value is used', () async {
      final output = await app.invoke(
        'agent.tools',
        bindings: const RpcContextBindings.empty().withValue(
          rpcAppMetadataKey,
          RpcAppMetadata(
            procedures: ProcedureMetadataRegistry(const []),
            dtoSchemas: DtoSchemaRegistry(const []),
          ),
        ),
      );

      expect((output! as Map)['methods'], isEmpty);
    });
  });

  group('Given an RpcHttpApp without app metadata', () {
    test(
      'When a handler reads it Then the call fails as INTERNAL_ERROR',
      () async {
        final app = _app();
        addTearDown(app.close);

        await expectLater(
          app.invoke('agent.tools'),
          throwsA(
            isA<RpcException>()
                .having((e) => e.code, 'code', RpcErrorCode.internalError)
                .having((e) => e.diagnostic, 'diagnostic', isA<StateError>()),
          ),
        );
      },
    );
  });
}
