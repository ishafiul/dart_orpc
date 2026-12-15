import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_openapi/dart_orpc_openapi.dart';
import 'package:test/test.dart';

const _orderDto = DtoSchemaMetadata(
  name: 'OrderDto',
  fields: [
    DtoFieldMetadata(wireName: 'sku', type: DtoStringType()),
    DtoFieldMetadata(wireName: 'tenantId', type: DtoStringType()),
  ],
);

JsonObject _document(List<ProcedureMetadata> procedures) =>
    createOpenApiDocument(
      title: 'API',
      procedures: ProcedureMetadataRegistry(procedures),
      schemas: DtoSchemaRegistry(const [_orderDto]),
    );

JsonObject _paths(List<ProcedureMetadata> procedures) =>
    _document(procedures)['paths'] as JsonObject;

JsonObject _post(JsonObject paths, String path) =>
    (paths[path] as JsonObject)['post'] as JsonObject;

void main() {
  group('Given a unary procedure without a REST mapping', () {
    late JsonObject operation;

    setUp(() {
      operation = _post(
        _paths(const [
          ProcedureMetadata(
            rpcMethod: 'order.create',
            controllerNamespace: 'order',
            methodName: 'create',
            inputTypeCode: 'OrderDto',
            outputTypeCode: 'OrderDto',
            description: 'Create an order.',
            securityRequirements: [ProcedureSecurityRequirement('bearerAuth')],
          ),
        ]),
        '/rpc/order.create',
      );
    });

    test('When documented then it is POST /rpc/{method} named after it', () {
      expect(operation['operationId'], 'order.create');
      expect(operation['tags'], ['order']);
      expect(operation['description'], 'Create an order.');
      expect(operation['security'], [
        {'bearerAuth': <String>[]},
      ]);
    });

    test('When documented then the body is the input itself', () {
      expect(operation['requestBody'], {
        'required': true,
        'content': {
          'application/json': {
            'schema': {r'$ref': '#/components/schemas/OrderDto'},
          },
        },
      });
    });

    test('When documented then the answer is the RPC envelope', () {
      final responses = operation['responses'] as JsonObject;
      final ok = responses['200'] as JsonObject;

      expect(
        ((ok['content'] as JsonObject)['application/json']
            as JsonObject)['schema'],
        {
          'type': 'object',
          'required': ['data'],
          'properties': {
            'data': {r'$ref': '#/components/schemas/OrderDto'},
          },
        },
      );
      expect(responses.keys, containsAll(['400', '401', '500', 'default']));
    });
  });

  test('Given an RPC-only procedure without input When documented then it '
      'has no request body', () {
    final operation = _post(
      _paths(const [
        ProcedureMetadata(
          rpcMethod: 'order.list',
          controllerNamespace: 'order',
          methodName: 'list',
          outputTypeCode: 'List<OrderDto>',
        ),
      ]),
      '/rpc/order.list',
    );

    expect(operation, isNot(contains('requestBody')));
  });

  test('Given an RPC-only procedure with nullable input When documented then '
      'the body is optional', () {
    final operation = _post(
      _paths(const [
        ProcedureMetadata(
          rpcMethod: 'order.search',
          controllerNamespace: 'order',
          methodName: 'search',
          inputTypeCode: 'OrderDto?',
          outputTypeCode: 'void',
        ),
      ]),
      '/rpc/order.search',
    );
    final ok = (operation['responses'] as JsonObject)['200'] as JsonObject;
    final schema =
        ((ok['content'] as JsonObject)['application/json']
                as JsonObject)['schema']
            as JsonObject;

    expect((operation['requestBody'] as JsonObject)['required'], isFalse);
    expect((schema['properties'] as JsonObject)['data'], {
      'description': 'Always null: the procedure returns nothing.',
    });
  });

  test('Given an RPC-only procedure with a header-bound field When documented '
      'then the field is a header parameter, not a body property', () {
    final operation = _post(
      _paths(const [
        ProcedureMetadata(
          rpcMethod: 'order.create',
          controllerNamespace: 'order',
          methodName: 'create',
          inputTypeCode: 'OrderDto',
          outputTypeCode: 'void',
          parameters: [
            ProcedureParameterMetadata(
              parameterName: 'tenantId',
              wireName: 'x-tenant-id',
              source: ProcedureParameterSourceKind.header,
              typeCode: 'String',
            ),
          ],
        ),
      ]),
      '/rpc/order.create',
    );
    final body =
        ((operation['requestBody'] as JsonObject)['content']
                as JsonObject)['application/json']
            as JsonObject;

    expect(operation['parameters'], [containsPair('in', 'header')]);
    expect(((body['schema'] as JsonObject)['properties'] as JsonObject).keys, [
      'sku',
    ]);
  });

  test('Given procedures with and without REST mappings and a stream When '
      'documented then only RPC-only unary ones are under /rpc, in path '
      'order', () {
    final paths = _paths(const [
      ProcedureMetadata(
        rpcMethod: 'order.watch',
        controllerNamespace: 'order',
        methodName: 'watch',
        kind: RpcProcedureKind.serverStream,
        outputTypeCode: 'OrderDto',
      ),
      ProcedureMetadata(
        rpcMethod: 'order.get',
        controllerNamespace: 'order',
        methodName: 'get',
        outputTypeCode: 'OrderDto',
        path: RestProcedureMetadata(method: 'GET', path: '/orders'),
      ),
      ProcedureMetadata(
        rpcMethod: 'b.call',
        controllerNamespace: 'b',
        methodName: 'call',
        outputTypeCode: 'void',
      ),
      ProcedureMetadata(
        rpcMethod: 'a.call',
        controllerNamespace: 'a',
        methodName: 'call',
        outputTypeCode: 'void',
      ),
    ]);

    expect(paths.keys, ['/orders', '/rpc/a.call', '/rpc/b.call']);
  });

  test('Given client-stream and bidirectional procedures When documented '
      'then neither appears, since only WebSocket RPC carries them', () {
    final paths = _paths(const [
      ProcedureMetadata(
        rpcMethod: 'sensor.sum',
        controllerNamespace: 'sensor',
        methodName: 'sum',
        kind: RpcProcedureKind.clientStream,
        inputTypeCode: 'ReadingDto',
        outputTypeCode: 'TotalDto',
      ),
      ProcedureMetadata(
        rpcMethod: 'sensor.running',
        controllerNamespace: 'sensor',
        methodName: 'running',
        kind: RpcProcedureKind.bidiStream,
        inputTypeCode: 'ReadingDto',
        outputTypeCode: 'TotalDto',
      ),
      ProcedureMetadata(
        rpcMethod: 'sensor.get',
        controllerNamespace: 'sensor',
        methodName: 'get',
        outputTypeCode: 'TotalDto',
      ),
    ]);

    expect(paths.keys, ['/rpc/sensor.get']);
  });
}
