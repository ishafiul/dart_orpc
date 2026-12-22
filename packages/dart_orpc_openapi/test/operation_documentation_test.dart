import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_openapi/dart_orpc_openapi.dart';
import 'package:test/test.dart';

const _examples = [
  ProcedureExampleMetadata(
    'rename',
    summary: 'Rename a todo',
    input: {'id': 1, 'title': 'Milk', 'trace': 't-1'},
    output: {'id': 1, 'title': 'Milk'},
  ),
  ProcedureExampleMetadata('bare'),
];

JsonObject _operation(ProcedureMetadata procedure, String path, String method) {
  final document = createOpenApiDocument(
    title: 'API',
    procedures: ProcedureMetadataRegistry([procedure]),
    schemas: DtoSchemaRegistry(const [
      DtoSchemaMetadata(
        name: 'TodoDto',
        fields: [
          DtoFieldMetadata(wireName: 'id', type: DtoIntegerType()),
          DtoFieldMetadata(wireName: 'title', type: DtoStringType()),
          DtoFieldMetadata(wireName: 'trace', type: DtoStringType()),
        ],
      ),
      DtoSchemaMetadata(
        name: 'UploadDto',
        fields: [DtoFieldMetadata(wireName: 'file', type: DtoFileType())],
      ),
    ]),
  );
  return ((document['paths'] as JsonObject)[path] as JsonObject)[method]
      as JsonObject;
}

JsonObject _json(Object? holder) =>
    ((holder as JsonObject)['content'] as JsonObject)['application/json']
        as JsonObject;

void main() {
  group('Given a deprecated procedure with a summary', () {
    JsonObject operation({String? description, String deprecation = ''}) =>
        _operation(
          ProcedureMetadata(
            rpcMethod: 'todo.list',
            controllerNamespace: 'todo',
            methodName: 'list',
            outputTypeCode: 'int',
            summary: 'List todos',
            description: description,
            deprecation: deprecation,
          ),
          '/rpc/todo.list',
          'post',
        );

    test('When documented Then the operation has both', () {
      expect(operation()['summary'], 'List todos');
      expect(operation()['deprecated'], isTrue);
      expect(operation(), isNot(contains('description')));
    });

    test('When it has a reason Then the description ends with it', () {
      expect(
        operation(description: 'All.', deprecation: 'Use page.')['description'],
        'All.\n\nDeprecated: Use page.',
      );
    });
  });

  test('Given a plain procedure When documented Then it has neither', () {
    final operation = _operation(
      const ProcedureMetadata(
        rpcMethod: 'todo.list',
        controllerNamespace: 'todo',
        methodName: 'list',
        outputTypeCode: 'int',
      ),
      '/rpc/todo.list',
      'post',
    );

    expect(operation, isNot(contains('summary')));
    expect(operation, isNot(contains('deprecated')));
    expect(
      _json((operation['responses'] as JsonObject)['200']),
      isNot(contains('examples')),
    );
  });

  group('Given examples of an RPC-only procedure', () {
    test('When documented Then they use the RPC body and envelope', () {
      final operation = _operation(
        const ProcedureMetadata(
          rpcMethod: 'todo.rename',
          controllerNamespace: 'todo',
          methodName: 'rename',
          inputTypeCode: 'TodoDto',
          outputTypeCode: 'TodoDto',
          examples: _examples,
        ),
        '/rpc/todo.rename',
        'post',
      );

      expect(_json(operation['requestBody'])['examples'], {
        'rename': {
          'summary': 'Rename a todo',
          'value': {'id': 1, 'title': 'Milk', 'trace': 't-1'},
        },
      });
      expect(_json((operation['responses'] as JsonObject)['200'])['examples'], {
        'rename': {
          'summary': 'Rename a todo',
          'value': {
            'data': {'id': 1, 'title': 'Milk'},
          },
        },
      });
    });
  });

  group('Given examples of a REST procedure', () {
    test('When documented Then each part of the input is where it is sent', () {
      final operation = _operation(
        const ProcedureMetadata(
          rpcMethod: 'todo.rename',
          controllerNamespace: 'todo',
          methodName: 'rename',
          path: RestProcedureMetadata(method: 'PUT', path: '/todos/:id'),
          inputTypeCode: 'TodoDto',
          outputTypeCode: 'TodoDto',
          examples: _examples,
          parameters: [
            ProcedureParameterMetadata(
              parameterName: 'id',
              wireName: 'id',
              source: ProcedureParameterSourceKind.path,
              typeCode: 'int',
            ),
            ProcedureParameterMetadata(
              parameterName: 'trace',
              wireName: 'x-trace',
              source: ProcedureParameterSourceKind.header,
              typeCode: 'String',
            ),
            ProcedureParameterMetadata(
              parameterName: 'input',
              wireName: 'input',
              source: ProcedureParameterSourceKind.body,
              typeCode: 'TodoDto',
            ),
          ],
        ),
        '/todos/{id}',
        'put',
      );

      final [id, trace] = (operation['parameters'] as List).cast<JsonObject>();
      expect(id['examples'], {
        'rename': {'summary': 'Rename a todo', 'value': 1},
      });
      expect(trace['examples'], {
        'rename': {'summary': 'Rename a todo', 'value': 't-1'},
      });
      expect(_json(operation['requestBody'])['examples'], {
        'rename': {
          'summary': 'Rename a todo',
          'value': {'title': 'Milk'},
        },
      });
      expect(_json((operation['responses'] as JsonObject)['200'])['examples'], {
        'rename': {
          'summary': 'Rename a todo',
          'value': {'id': 1, 'title': 'Milk'},
        },
      });
    });

    test('When it streams events Then the output is an event example', () {
      final operation = _operation(
        const ProcedureMetadata(
          rpcMethod: 'todo.watch',
          controllerNamespace: 'todo',
          methodName: 'watch',
          kind: RpcProcedureKind.serverStream,
          path: RestProcedureMetadata(
            method: 'GET',
            path: '/events',
            responseKind: RestResponseKind.sse,
          ),
          outputTypeCode: 'int',
          examples: [ProcedureExampleMetadata('tick', output: 1)],
        ),
        '/events',
        'get',
      );

      expect((operation['x-dart-orpc-stream'] as JsonObject)['eventExamples'], {
        'tick': {'value': 1},
      });
    });
  });

  test('Given an example of a file upload When documented Then the multipart '
      'body has none', () {
    final operation = _operation(
      const ProcedureMetadata(
        rpcMethod: 'todo.attach',
        controllerNamespace: 'todo',
        methodName: 'attach',
        inputTypeCode: 'UploadDto',
        outputTypeCode: 'int',
        examples: [
          ProcedureExampleMetadata('a', input: {'file': 'x'}),
        ],
      ),
      '/rpc/todo.attach',
      'post',
    );

    final content =
        ((operation['requestBody'] as JsonObject)['content'] as JsonObject)
            .values
            .single;
    expect(content, isNot(contains('examples')));
  });
}
