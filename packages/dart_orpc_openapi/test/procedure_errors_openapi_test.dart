import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_openapi/dart_orpc_openapi.dart';
import 'package:test/test.dart';

const _errorResponse = {r'$ref': '#/components/schemas/RpcErrorResponse'};

const _outOfStockSchema = DtoSchemaMetadata(
  name: 'OutOfStock',
  fields: [DtoFieldMetadata(wireName: 'sku', type: DtoStringType())],
);

const _outOfStock = ProcedureErrorMetadata(
  RpcErrorCode('OUT_OF_STOCK', 409),
  detailsTypeCode: 'OutOfStock',
  message: 'The item is out of stock.',
);

const _outOfStockEnvelope = {
  'allOf': [
    _errorResponse,
    {
      'type': 'object',
      'properties': {
        'error': {
          'type': 'object',
          'required': ['details'],
          'properties': {
            'code': {
              'type': 'string',
              'enum': ['OUT_OF_STOCK'],
            },
            'message': {
              'type': 'string',
              'example': 'The item is out of stock.',
            },
            'details': {r'$ref': '#/components/schemas/OutOfStock'},
          },
        },
      },
    },
  ],
};

void main() {
  group('Given a REST procedure without input, guards or errors', () {
    late Map<String, dynamic> responses;

    setUp(() {
      responses = _restResponses(
        const ProcedureMetadata(
          rpcMethod: 'item.list',
          controllerNamespace: 'item',
          methodName: 'list',
          outputTypeCode: 'String',
          path: RestProcedureMetadata(method: 'GET', path: '/items'),
        ),
      );
    });

    test('When documented Then only INTERNAL_ERROR and default are listed', () {
      expect(responses.keys, ['200', '500', 'default']);
      expect(responses['500'], {
        'description': 'INTERNAL_ERROR',
        'content': {
          'application/json': {'schema': _errorResponse},
        },
      });
    });
  });

  group('Given a guarded REST procedure with a body', () {
    late Map<String, dynamic> responses;

    setUp(() {
      responses = _restResponses(
        const ProcedureMetadata(
          rpcMethod: 'item.create',
          controllerNamespace: 'item',
          methodName: 'create',
          outputTypeCode: 'String',
          inputTypeCode: 'String',
          guardTypes: ['AuthGuard'],
          path: RestProcedureMetadata(method: 'POST', path: '/items'),
          parameters: [
            ProcedureParameterMetadata(
              parameterName: 'name',
              wireName: 'name',
              source: ProcedureParameterSourceKind.body,
              typeCode: 'String',
            ),
          ],
        ),
      );
    });

    test('When documented Then the errors the framework raises are listed', () {
      expect(responses.keys, [
        '200',
        '400',
        '401',
        '403',
        '413',
        '415',
        '500',
        'default',
      ]);
      expect(responses['415']['description'], 'UNSUPPORTED_MEDIA_TYPE');
    });
  });

  group('Given a procedure declaring errors', () {
    late JsonObject document;
    late Map<String, dynamic> responses;

    setUp(() {
      document = createOpenApiDocument(
        title: 'API',
        schemas: DtoSchemaRegistry(const [_outOfStockSchema]),
        procedures: ProcedureMetadataRegistry(const [
          ProcedureMetadata(
            rpcMethod: 'order.place',
            controllerNamespace: 'order',
            methodName: 'place',
            outputTypeCode: 'String',
            path: RestProcedureMetadata(method: 'POST', path: '/orders'),
            errors: [
              ProcedureErrorMetadata(RpcErrorCode.notFound),
              ProcedureErrorMetadata(RpcErrorCode.conflict),
              _outOfStock,
              ProcedureErrorMetadata(RpcErrorCode('CART_LOCKED', 423)),
              ProcedureErrorMetadata(RpcErrorCode('ORDER_GONE', 410)),
            ],
          ),
        ]),
      );
      responses = _responses(document, '/orders', 'post');
    });

    test('When documented Then every declared status is listed in order', () {
      expect(responses.keys, [
        '200',
        '404',
        '409',
        '410',
        '423',
        '500',
        'default',
      ]);
    });

    test('When a status has bare codes Then they share RpcErrorResponse', () {
      expect(responses['423'], {
        'description': 'CART_LOCKED',
        'content': {
          'application/json': {'schema': _errorResponse},
        },
      });
    });

    test('When a status mixes bare and typed codes Then the schema is anyOf '
        'the shared envelope and the typed one', () {
      expect(responses['409'], {
        'description': 'CONFLICT, OUT_OF_STOCK',
        'content': {
          'application/json': {
            'schema': {
              'anyOf': [_errorResponse, _outOfStockEnvelope],
            },
          },
        },
      });
    });

    test('When documented Then the details DTO is a component', () {
      final schemas =
          (document['components'] as JsonObject)['schemas'] as JsonObject;
      expect(schemas['OutOfStock'], isA<JsonObject>());
    });
  });

  group('Given an RPC-only procedure declaring a typed error', () {
    test('When documented Then /rpc/{method} lists its envelope', () {
      final document = createOpenApiDocument(
        title: 'API',
        schemas: DtoSchemaRegistry(const [_outOfStockSchema]),
        procedures: ProcedureMetadataRegistry(const [
          ProcedureMetadata(
            rpcMethod: 'order.place',
            controllerNamespace: 'order',
            methodName: 'place',
            inputTypeCode: 'String',
            outputTypeCode: 'String',
            errors: [_outOfStock],
          ),
        ]),
      );
      final responses = _responses(document, '/rpc/order.place', 'post');

      expect(responses.keys, [
        '200',
        '400',
        '409',
        '413',
        '415',
        '500',
        'default',
      ]);
      expect(
        responses['409']['content']['application/json']['schema'],
        _outOfStockEnvelope,
      );
    });
  });

  group('Given a procedure declaring a framework error', () {
    test('When documented Then the code is listed once', () {
      final responses = _restResponses(
        const ProcedureMetadata(
          rpcMethod: 'item.get',
          controllerNamespace: 'item',
          methodName: 'get',
          outputTypeCode: 'String',
          path: RestProcedureMetadata(method: 'GET', path: '/items'),
          errors: [ProcedureErrorMetadata(RpcErrorCode.internalError)],
        ),
      );

      expect(responses['500']['description'], 'INTERNAL_ERROR');
    });
  });
}

Map<String, dynamic> _restResponses(ProcedureMetadata procedure) {
  final document = createOpenApiDocument(
    title: 'API',
    procedures: ProcedureMetadataRegistry([procedure]),
  );
  return _responses(
    document,
    procedure.path!.path,
    procedure.path!.method.toLowerCase(),
  );
}

Map<String, dynamic> _responses(
  JsonObject document,
  String path,
  String method,
) {
  final paths = document['paths'] as JsonObject;
  final operation = (paths[path] as JsonObject)[method] as JsonObject;
  return operation['responses'] as Map<String, dynamic>;
}
