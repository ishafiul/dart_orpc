import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_openapi/dart_orpc_openapi.dart';
import 'package:test/test.dart';

void main() {
  test(
    'declared REST responses and the errors a call can meet appear in OpenAPI',
    () {
      final document = createOpenApiDocument(
        title: 'API',
        procedures: ProcedureMetadataRegistry([
          const ProcedureMetadata(
            rpcMethod: 'items.create',
            controllerNamespace: 'items',
            methodName: 'create',
            outputTypeCode: 'String',
            path: RestProcedureMetadata(
              method: 'POST',
              path: '/items',
              statusCode: 201,
              headers: {'x-version': '1'},
            ),
          ),
        ]),
      );
      final paths = document['paths'] as Map;
      final responses = paths['/items']['post']['responses'] as Map;
      expect(responses.containsKey('200'), isFalse);
      expect(responses['201']['headers']['x-version']['example'], '1');
      expect(responses['201']['content']['application/json']['schema'], {
        'type': 'string',
      });
      expect(responses.keys, ['201', '500', 'default']);
      expect(responses['500']['description'], 'INTERNAL_ERROR');
    },
  );

  group('Given the shared RpcErrorBody component', () {
    late JsonObject errorBody;

    setUp(() {
      final document = createOpenApiDocument(
        title: 'API',
        procedures: ProcedureMetadataRegistry(const []),
      );
      final components = document['components'] as JsonObject;
      errorBody =
          (components['schemas'] as JsonObject)['RpcErrorBody'] as JsonObject;
    });

    test('When read then details is an optional property', () {
      expect(errorBody['required'], ['code', 'message']);
      expect((errorBody['properties'] as JsonObject).keys, [
        'code',
        'message',
        'details',
      ]);
    });

    test('When read then code lists every built-in code', () {
      final code =
          (errorBody['properties'] as JsonObject)['code'] as JsonObject;

      expect(code['type'], 'string');
      expect(code.containsKey('enum'), isFalse);
      for (final builtIn in RpcErrorCode.builtIn) {
        expect(
          code['description'],
          contains('`${builtIn.wireName}` (${builtIn.statusCode})'),
        );
      }
      expect(code['description'], contains('`METHOD_NOT_ALLOWED` (405)'));
    });

    test('When read then details is an open object', () {
      final details =
          (errorBody['properties'] as JsonObject)['details'] as JsonObject;

      expect(details['type'], 'object');
      expect(details['additionalProperties'], isTrue);
    });

    test('When read then details documents the reserved issues key', () {
      final details =
          (errorBody['properties'] as JsonObject)['details'] as JsonObject;

      expect(details['description'], contains('`issues`'));
      expect(details['description'], contains('reserved'));
    });

    test('When read then details documents optional validation issues', () {
      final details =
          (errorBody['properties'] as JsonObject)['details'] as JsonObject;
      final issues =
          (details['properties'] as JsonObject)['issues'] as JsonObject;
      final item = issues['items'] as JsonObject;
      final properties = item['properties'] as JsonObject;

      expect(details['required'], isNull);
      expect(issues['type'], 'array');
      expect(item['required'], ['path', 'code', 'message']);
      expect(properties['path'], {
        'type': 'array',
        'description': isA<String>(),
        'items': {
          'oneOf': [
            {'type': 'string'},
            {'type': 'integer', 'minimum': 0},
          ],
        },
      });
      expect(properties['code'], containsPair('type', 'string'));
      expect((properties['code'] as JsonObject).containsKey('enum'), isFalse);
      expect(properties['message'], containsPair('type', 'string'));
    });

    test('When matched against the wire example then every field fits', () {
      final details =
          (errorBody['properties'] as JsonObject)['details'] as JsonObject;
      final item =
          (((details['properties'] as JsonObject)['issues']
                      as JsonObject)['items']
                  as JsonObject)['properties']
              as JsonObject;
      final example = RpcValidationIssue(
        path: ['items', 0, 'name'],
        code: 'required',
        message: 'name is required',
      ).toJson();

      expect(item.keys.toSet(), example.keys.toSet());
      for (final segment in example['path']! as List<Object?>) {
        expect(segment is String || segment is int, isTrue);
      }
      expect(details['additionalProperties'], isTrue);
    });
  });

  test('Given an operation When its default response is read Then it names the '
      'NOT_FOUND and METHOD_NOT_ALLOWED answers', () {
    final document = createOpenApiDocument(
      title: 'API',
      procedures: ProcedureMetadataRegistry([
        const ProcedureMetadata(
          rpcMethod: 'items.list',
          controllerNamespace: 'items',
          methodName: 'list',
          outputTypeCode: 'String',
        ),
      ]),
    );
    final operation =
        ((document['paths']! as JsonObject)['/rpc/items.list']!
                as JsonObject)['post']!
            as JsonObject;
    final fallback =
        (operation['responses']! as JsonObject)['default']! as JsonObject;

    expect(fallback['description'], contains('404 `NOT_FOUND`'));
    expect(fallback['description'], contains('405 `METHOD_NOT_ALLOWED`'));
    expect(fallback['description'], contains('`Allow`'));
  });

  group('Given createOpenApiDocument', () {
    test('When passed REST procedure metadata and Luthor schemas then it builds an OpenAPI document with components', () {
      final document = createOpenApiDocument(
        title: 'Example API',
        procedures: ProcedureMetadataRegistry([
          const ProcedureMetadata(
            rpcMethod: 'user.getByIdRest',
            controllerNamespace: 'user',
            methodName: 'getByIdRest',
            path: RestProcedureMetadata(method: 'GET', path: '/users/:id'),
            outputTypeCode: 'UserResponseDto',
            description: 'Resolve a user by id.',
            tags: ['user'],
            parameters: [
              ProcedureParameterMetadata(
                parameterName: 'id',
                wireName: 'id',
                source: ProcedureParameterSourceKind.path,
                typeCode: 'String',
              ),
              ProcedureParameterMetadata(
                parameterName: 'include',
                wireName: 'include',
                source: ProcedureParameterSourceKind.query,
                typeCode: 'String?',
              ),
              ProcedureParameterMetadata(
                parameterName: 'tenantId',
                wireName: 'x-tenant-id',
                source: ProcedureParameterSourceKind.header,
                typeCode: 'String?',
              ),
            ],
          ),
        ]),
        schemas: DtoSchemaRegistry([_userResponseDto]),
      );

      expect(document['openapi'], '3.0.3');
      expect(document['info'], {'title': 'Example API', 'version': '1.0.0'});

      final paths = document['paths'] as Map<String, Object?>;
      final operation =
          (paths['/users/{id}'] as Map<String, Object?>)['get']
              as Map<String, Object?>;
      final parameters = operation['parameters'] as List<Object?>;
      final successResponse =
          ((operation['responses'] as Map<String, Object?>)['200']
                  as Map<String, Object?>)['content']
              as Map<String, Object?>;
      final schemas =
          ((document['components'] as Map<String, Object?>)['schemas']
              as Map<String, Object?>);

      expect(operation['operationId'], 'user.getByIdRest');
      expect(operation['description'], 'Resolve a user by id.');
      expect(operation['tags'], ['user']);
      expect(parameters, hasLength(3));
      expect(parameters.first, {
        'name': 'id',
        'in': 'path',
        'required': true,
        'schema': {'type': 'string'},
        'x-rpc-parameter': 'id',
        'x-rpc-method': 'user.getByIdRest',
      });
      expect(((parameters[1] as Map<String, Object?>)['required']), isFalse);
      expect(parameters[2], {
        'name': 'x-tenant-id',
        'in': 'header',
        'required': false,
        'schema': {'type': 'string'},
        'x-rpc-parameter': 'tenantId',
        'x-rpc-method': 'user.getByIdRest',
      });
      expect(successResponse, {
        'application/json': {
          'schema': {'\$ref': '#/components/schemas/UserResponseDto'},
        },
      });
      expect(schemas['UserResponseDto'], {
        'type': 'object',
        'properties': {
          'id': {'type': 'string', 'minLength': 1},
          'name': {'type': 'string', 'minLength': 1},
        },
        'required': ['id', 'name'],
      });
      expect(schemas['RpcErrorResponse'], isNotNull);
    });

    test('When the docs page loads a script then its version and hash are '
        'pinned', () {
      final html = createScalarHtml(title: 'API');

      expect(html, matches(RegExp(r'src="https://[^"]*@\d+\.\d+\.\d+/')));
      expect(html, matches(RegExp('integrity="sha384-[A-Za-z0-9+/]{64}"')));
      expect(html, contains('crossorigin="anonymous"'));
    });

    test('When building Scalar docs HTML then it embeds the configured OpenAPI URL', () {
      final html = createScalarHtml(
        title: 'Example API Docs',
        openApiPath: '/openapi.json',
      );

      expect(html, contains('<title>Example API Docs</title>'));
      expect(html, contains('data-url="/openapi.json"'));
      expect(html, contains('@scalar/api-reference'));
    });

    test('When OpenAPI servers are provided then the document includes the servers array', () {
      final document = createOpenApiDocument(
        title: 'Example API',
        servers: const [
          OpenApiServer(
            url: 'https://api.example.com',
            description: 'Production',
          ),
          OpenApiServer(url: 'http://localhost:3000'),
        ],
        procedures: ProcedureMetadataRegistry(const []),
      );

      expect(document['servers'], [
        {'url': 'https://api.example.com', 'description': 'Production'},
        {'url': 'http://localhost:3000'},
      ]);
    });

    test('When a procedure requires bearer auth then OpenAPI exposes Scalar security metadata', () {
      final document = createOpenApiDocument(
        title: 'Secure API',
        procedures: ProcedureMetadataRegistry([
          const ProcedureMetadata(
            rpcMethod: 'todo.list',
            controllerNamespace: 'todo',
            methodName: 'list',
            path: RestProcedureMetadata(method: 'GET', path: '/todos'),
            outputTypeCode: 'TodoListDto',
            securityRequirements: [ProcedureSecurityRequirement('bearerAuth')],
          ),
          const ProcedureMetadata(
            rpcMethod: 'auth.login',
            controllerNamespace: 'auth',
            methodName: 'login',
            path: RestProcedureMetadata(method: 'POST', path: '/login'),
            outputTypeCode: 'TokenDto',
          ),
        ]),
      );

      expect(
        (document['components'] as Map<String, Object?>)['securitySchemes'],
        {
          'bearerAuth': {
            'type': 'http',
            'scheme': 'bearer',
            'bearerFormat': 'JWT',
          },
        },
      );
      final paths = document['paths'] as Map<String, Object?>;
      final protectedOperation =
          (paths['/todos'] as Map<String, Object?>)['get']
              as Map<String, Object?>;
      final publicOperation =
          (paths['/login'] as Map<String, Object?>)['post']
              as Map<String, Object?>;
      expect(protectedOperation['security'], [
        {'bearerAuth': <String>[]},
      ]);
      expect(publicOperation.containsKey('security'), isFalse);
    });

    test('When a server stream has an SSE mapping then OpenAPI documents its event schema and terminal events', () {
      final document = createOpenApiDocument(
        title: 'Streaming API',
        procedures: ProcedureMetadataRegistry([
          const ProcedureMetadata(
            rpcMethod: 'chat.watchMessages',
            controllerNamespace: 'chat',
            methodName: 'watchMessages',
            kind: RpcProcedureKind.serverStream,
            path: RestProcedureMetadata(
              method: 'GET',
              path: '/channels/:channelId/messages',
              responseKind: RestResponseKind.sse,
            ),
            outputTypeCode: 'MessageDto',
          ),
          const ProcedureMetadata(
            rpcMethod: 'chat.websocketOnly',
            controllerNamespace: 'chat',
            methodName: 'websocketOnly',
            kind: RpcProcedureKind.serverStream,
            outputTypeCode: 'MessageDto',
          ),
        ]),
        schemas: DtoSchemaRegistry(const [
          DtoSchemaMetadata(
            name: 'MessageDto',
            fields: [
              DtoFieldMetadata(wireName: 'id', type: DtoStringType()),
              DtoFieldMetadata(wireName: 'text', type: DtoStringType()),
            ],
          ),
        ]),
      );

      final paths = document['paths'] as Map<String, Object?>;
      final operation =
          (paths['/channels/{channelId}/messages']
                  as Map<String, Object?>)['get']
              as Map<String, Object?>;
      final success =
          (operation['responses'] as Map<String, Object?>)['200']
              as Map<String, Object?>;
      final extension = operation['x-dart-orpc-stream'] as Map<String, Object?>;

      expect((success['content'] as Map<String, Object?>).keys, [
        'text/event-stream',
      ]);
      expect(extension, {
        'kind': 'server-stream',
        'eventSchema': {'\$ref': '#/components/schemas/MessageDto'},
        'terminalEvents': {
          'complete': 'dart-orpc-complete',
          'error': 'dart-orpc-error',
        },
      });
      expect(paths.keys, hasLength(1));
    });

    test('When an SSE stream is resumable then OpenAPI documents its cursor and the Last-Event-ID header', () {
      final document = createOpenApiDocument(
        title: 'Streaming API',
        procedures: ProcedureMetadataRegistry([
          const ProcedureMetadata(
            rpcMethod: 'feed.watch',
            controllerNamespace: 'feed',
            methodName: 'watch',
            kind: RpcProcedureKind.serverStream,
            path: RestProcedureMetadata(
              method: 'GET',
              path: '/feed',
              responseKind: RestResponseKind.sse,
            ),
            outputTypeCode: 'String',
            resumeCursorKey: 'seq',
          ),
        ]),
        schemas: DtoSchemaRegistry(const []),
      );

      final operation =
          ((document['paths'] as Map<String, Object?>)['/feed']
                  as Map<String, Object?>)['get']
              as Map<String, Object?>;
      final extension = operation['x-dart-orpc-stream'] as Map<String, Object?>;
      final parameters = operation['parameters'] as List<Object?>;

      expect(extension['resumeCursor'], 'seq');
      expect(parameters, [
        isA<Map<String, Object?>>()
            .having((p) => p['name'], 'name', 'Last-Event-ID')
            .having((p) => p['in'], 'in', 'header')
            .having((p) => p['required'], 'required', false),
      ]);
    });

    test('When a REST operation shares one input DTO between path, header, and body then the request body schema excludes externally-bound fields', () {
      final document = createOpenApiDocument(
        title: 'Example API',
        procedures: ProcedureMetadataRegistry([
          const ProcedureMetadata(
            rpcMethod: 'user.update',
            controllerNamespace: 'user',
            methodName: 'update',
            path: RestProcedureMetadata(method: 'POST', path: '/users/:id'),
            inputTypeCode: 'UpdateUserDto',
            outputTypeCode: 'UserResponseDto',
            parameters: [
              ProcedureParameterMetadata(
                parameterName: 'id',
                wireName: 'id',
                source: ProcedureParameterSourceKind.path,
                typeCode: 'String',
              ),
              ProcedureParameterMetadata(
                parameterName: 'tenantId',
                wireName: 'x-tenant-id',
                source: ProcedureParameterSourceKind.header,
                typeCode: 'String?',
              ),
              ProcedureParameterMetadata(
                parameterName: 'input',
                wireName: 'input',
                source: ProcedureParameterSourceKind.body,
                typeCode: 'UpdateUserDto',
              ),
            ],
          ),
        ]),
        schemas: DtoSchemaRegistry(const [
          DtoSchemaMetadata(
            name: 'UpdateUserDto',
            fields: [
              DtoFieldMetadata(
                wireName: 'id',
                type: DtoStringType(),
                constraints: DtoFieldConstraints(min: 1),
              ),
              DtoFieldMetadata(
                wireName: 'tenantId',
                type: DtoStringType(),
                nullable: true,
                required: false,
              ),
              DtoFieldMetadata(
                wireName: 'name',
                type: DtoStringType(),
                constraints: DtoFieldConstraints(min: 1),
              ),
              DtoFieldMetadata(
                wireName: 'nickname',
                type: DtoStringType(),
                nullable: true,
                required: false,
              ),
            ],
          ),
          _userResponseDto,
        ]),
      );

      final operation =
          ((((document['paths'] as Map<String, Object?>)['/users/{id}']
                      as Map<String, Object?>)['post']
                  as Map<String, Object?>)['requestBody']
              as Map<String, Object?>);
      final schema =
          (((operation['content'] as Map<String, Object?>)['application/json']
                  as Map<String, Object?>)['schema']
              as Map<String, Object?>);

      expect(operation['required'], isTrue);
      expect(
        (schema['properties'] as Map<String, Object?>).containsKey('id'),
        isFalse,
      );
      expect(
        (schema['properties'] as Map<String, Object?>).containsKey('tenantId'),
        isFalse,
      );
      expect(
        (schema['properties'] as Map<String, Object?>).containsKey('name'),
        isTrue,
      );
      expect((schema['required'] as List<Object?>), ['name']);
    });

    test('When schema components use scalar constraints, lists, and maps then OpenAPI preserves their shapes', () {
      final registry = DtoSchemaRegistry([
        DtoSchemaMetadata(
          name: 'Constraints',
          fields: [
            _optional(
              'bounded',
              const DtoStringType(),
              const DtoFieldConstraints(min: 2, max: 8),
            ),
            _optional(
              'exact',
              const DtoStringType(),
              const DtoFieldConstraints(length: 4),
            ),
            _optional(
              'email',
              const DtoStringType(),
              const DtoFieldConstraints(format: DtoStringFormat.email),
            ),
            _optional(
              'date',
              const DtoStringType(),
              const DtoFieldConstraints(format: DtoStringFormat.dateTime),
            ),
            _optional(
              'uri',
              const DtoStringType(),
              const DtoFieldConstraints(format: DtoStringFormat.uri),
            ),
            _optional(
              'uuid',
              const DtoStringType(),
              const DtoFieldConstraints(format: DtoStringFormat.uuid),
            ),
            _optional(
              'pattern',
              const DtoStringType(),
              const DtoFieldConstraints(pattern: r'^[a-z]+$'),
            ),
            _optional(
              'integer',
              const DtoIntegerType(),
              const DtoFieldConstraints(min: 1, max: 9),
            ),
            _optional(
              'number',
              const DtoNumberType(),
              const DtoFieldConstraints(min: 0.5, max: 9.5),
            ),
            _optional('flag', const DtoBooleanType()),
            _optional('emptyList', const DtoListType(DtoAnyType())),
            _optional('strings', const DtoListType(DtoStringType())),
            _optional('map', const DtoMapType(DtoBooleanType())),
          ],
        ),
      ]);
      final document = createOpenApiDocument(
        title: 'Constraints API',
        description: 'All supported validation shapes.',
        procedures: ProcedureMetadataRegistry(const []),
        schemas: registry,
      );
      final schemas =
          (document['components'] as Map<String, Object?>)['schemas']
              as Map<String, Object?>;
      final constraints = schemas['Constraints'] as Map<String, Object?>;
      final properties = constraints['properties'] as Map<String, Object?>;

      expect(registry.names, ['Constraints']);
      expect(registry['Constraints'], isNotNull);
      expect(document['info'], {
        'title': 'Constraints API',
        'version': '1.0.0',
        'description': 'All supported validation shapes.',
      });
      expect(properties['bounded'], {
        'type': 'string',
        'minLength': 2,
        'maxLength': 8,
      });
      expect(properties['exact'], {
        'type': 'string',
        'minLength': 4,
        'maxLength': 4,
      });
      expect((properties['email'] as Map)['format'], 'email');
      expect((properties['date'] as Map)['format'], 'date-time');
      expect((properties['uri'] as Map)['format'], 'uri');
      expect((properties['uuid'] as Map)['format'], 'uuid');
      expect((properties['pattern'] as Map)['pattern'], r'^[a-z]+$');
      expect(properties['integer'], {
        'type': 'integer',
        'format': 'int64',
        'minimum': 1,
        'maximum': 9,
      });
      expect(properties['number'], {
        'type': 'number',
        'minimum': 0.5,
        'maximum': 9.5,
      });
      expect(properties['flag'], {'type': 'boolean'});
      expect(properties['emptyList'], {'type': 'array', 'items': {}});
      expect(properties['strings'], {
        'type': 'array',
        'items': {'type': 'string'},
      });
      expect(properties['map'], {
        'type': 'object',
        'additionalProperties': {'type': 'boolean'},
      });
    });

    test('When contracts use built-in and unknown type codes then OpenAPI emits stable fallback schemas', () {
      const typeCodes = [
        'int',
        'double',
        'num',
        'bool',
        'JsonObject',
        'Map<String, Object?>',
        'List<String>',
        'UnknownDto',
      ];
      final document = createOpenApiDocument(
        title: 'Types API',
        procedures: ProcedureMetadataRegistry([
          for (var index = 0; index < typeCodes.length; index++)
            ProcedureMetadata(
              rpcMethod: 'types.$index',
              controllerNamespace: 'types',
              methodName: 'type$index',
              path: RestProcedureMetadata(
                method: index.isEven ? 'GET' : 'POST',
                path: '/types/$index',
              ),
              outputTypeCode: typeCodes[index],
            ),
        ]),
      );
      final paths = document['paths'] as Map<String, Object?>;
      Map<String, Object?> schemaAt(int index) {
        final operation =
            (paths['/types/$index'] as Map<String, Object?>)[index.isEven
                    ? 'get'
                    : 'post']
                as Map<String, Object?>;
        final responses = operation['responses'] as Map<String, Object?>;
        final response = responses['200'] as Map<String, Object?>;
        final content = response['content'] as Map<String, Object?>;
        final mediaType = content['application/json'] as Map<String, Object?>;
        return mediaType['schema'] as Map<String, Object?>;
      }

      final schemas = [
        for (var index = 0; index < typeCodes.length; index++) schemaAt(index),
      ];

      expect(schemas, [
        {'type': 'integer', 'format': 'int64'},
        {'type': 'number'},
        {'type': 'number'},
        {'type': 'boolean'},
        {'type': 'object'},
        {'type': 'object'},
        {
          'type': 'array',
          'items': {'type': 'string'},
        },
        {'type': 'object'},
      ]);
    });

    test('When a REST procedure returns void then OpenAPI documents a contentless 204 response', () {
      final document = createOpenApiDocument(
        title: 'Status API',
        procedures: ProcedureMetadataRegistry([
          const ProcedureMetadata(
            rpcMethod: 'status.clear',
            controllerNamespace: 'status',
            methodName: 'clear',
            path: RestProcedureMetadata(method: 'DELETE', path: '/status'),
            outputTypeCode: 'void',
          ),
        ]),
      );
      final paths = document['paths'] as Map<String, Object?>;
      final operation =
          (paths['/status'] as Map<String, Object?>)['delete']
              as Map<String, Object?>;
      final responses = operation['responses'] as Map<String, Object?>;

      expect(responses, contains('204'));
      expect(responses, isNot(contains('200')));
      expect(responses['204'], {
        'description': 'Successful response with no content.',
      });
    });

    test('When a DTO has enum fields then their values are documented', () {
      final properties = _componentProperties(const [
        DtoSchemaMetadata(
          name: 'EnumDto',
          fields: [
            DtoFieldMetadata(
              wireName: 'role',
              type: DtoEnumType(['admin', 'member']),
            ),
            DtoFieldMetadata(wireName: 'level', type: DtoEnumType([1, 2])),
          ],
        ),
      ], 'EnumDto');

      expect(properties['role'], {
        'type': 'string',
        'enum': ['admin', 'member'],
      });
      expect(properties['level'], {
        'type': 'integer',
        'enum': [1, 2],
      });
    });

    test('When a field has a custom validator then it is marked', () {
      final properties = _componentProperties(const [
        DtoSchemaMetadata(
          name: 'CustomDto',
          fields: [
            DtoFieldMetadata(
              wireName: 'checked',
              type: DtoStringType(),
              constraints: DtoFieldConstraints(min: 1),
              customValidation: true,
            ),
          ],
        ),
      ], 'CustomDto');

      expect(properties['checked'], {
        'type': 'string',
        'minLength': 1,
        'x-dart-orpc-custom-validation': true,
      });
    });

    test('When list and any fields are described then their shapes are '
        'documented', () {
      final properties = _componentProperties(const [
        DtoSchemaMetadata(
          name: 'ShapesDto',
          fields: [
            DtoFieldMetadata(
              wireName: 'tags',
              type: DtoListType(DtoStringType()),
              constraints: DtoFieldConstraints(min: 1, max: 5),
            ),
            DtoFieldMetadata(
              wireName: 'extra',
              type: DtoAnyType(),
              nullable: true,
              required: false,
            ),
          ],
        ),
      ], 'ShapesDto');

      expect(properties['tags'], {
        'type': 'array',
        'items': {'type': 'string'},
        'minItems': 1,
        'maxItems': 5,
      });
      expect(properties['extra'], <String, Object?>{});
    });

    test('When a DTO is strict then it forbids additional properties', () {
      final schemas = _componentSchemas(const [
        DtoSchemaMetadata(
          name: 'StrictDto',
          fields: [DtoFieldMetadata(wireName: 'id', type: DtoStringType())],
          unknownKeys: DtoUnknownKeys.strict,
        ),
        DtoSchemaMetadata(
          name: 'StripDto',
          fields: [DtoFieldMetadata(wireName: 'id', type: DtoStringType())],
        ),
        DtoSchemaMetadata(
          name: 'PassthroughDto',
          fields: [DtoFieldMetadata(wireName: 'id', type: DtoStringType())],
          unknownKeys: DtoUnknownKeys.passthrough,
        ),
      ]);

      expect(schemas['StrictDto'], {
        'type': 'object',
        'properties': {
          'id': {'type': 'string'},
        },
        'required': ['id'],
        'additionalProperties': false,
      });
      expect(
        schemas['StripDto'] as Map<String, Object?>,
        isNot(contains('additionalProperties')),
      );
      expect(
        schemas['PassthroughDto'] as Map<String, Object?>,
        isNot(contains('additionalProperties')),
      );
    });

    test('When DTOs reference DTOs then fields use component refs', () {
      final schemas = _componentSchemas(const [
        DtoSchemaMetadata(
          name: 'NodeDto',
          fields: [
            DtoFieldMetadata(
              wireName: 'children',
              type: DtoListType(DtoObjectType('NodeDto')),
            ),
            DtoFieldMetadata(
              wireName: 'parent',
              type: DtoObjectType('NodeDto'),
              nullable: true,
              required: false,
            ),
          ],
        ),
      ]);
      final node = schemas['NodeDto'] as Map<String, Object?>;

      expect(node['properties'], {
        'children': {
          'type': 'array',
          'items': {r'$ref': '#/components/schemas/NodeDto'},
        },
        'parent': {
          'allOf': [
            {r'$ref': '#/components/schemas/NodeDto'},
          ],
          'nullable': true,
        },
      });
      expect(node['required'], ['children']);
    });

    test(
      'When Scalar values contain HTML then text and attributes are escaped',
      () {
        final html = createScalarHtml(
          title: 'Docs <unsafe> & useful',
          openApiPath: '/openapi?label="one"&kind=\'two\'',
        );

        expect(html, contains('Docs &lt;unsafe&gt; &amp; useful'));
        expect(
          html,
          contains(
            'data-url="/openapi?label=&quot;one&quot;&amp;kind=&#39;two&#39;"',
          ),
        );
      },
    );
  });

  group('Given an output DTO missing from the schema registry', () {
    JsonObject build({bool strictSchemas = false}) => createOpenApiDocument(
      title: 'Example API',
      strictSchemas: strictSchemas,
      procedures: ProcedureMetadataRegistry([
        const ProcedureMetadata(
          rpcMethod: 'cart.get',
          controllerNamespace: 'cart',
          methodName: 'get',
          outputTypeCode: 'CartDto',
        ),
      ]),
    );

    test('When the document is built Then the output is an open object', () {
      final paths = build()['paths']! as JsonObject;
      final operation =
          (paths['/rpc/cart.get']! as JsonObject)['post']! as JsonObject;
      final ok = (operation['responses']! as JsonObject)['200']! as JsonObject;
      final schema =
          ((ok['content']! as JsonObject)['application/json']!
                  as JsonObject)['schema']!
              as JsonObject;

      expect(schema['properties'], {
        'data': {'type': 'object'},
      });
    });

    test('When schemas are strict Then building the document throws', () {
      expect(
        () => build(strictSchemas: true),
        throwsA(
          isA<ArgumentError>().having(
            (error) => error.invalidValue,
            'invalidValue',
            'CartDto',
          ),
        ),
      );
    });
  });

  group('Given parameters bound from DTO fields', () {
    late List<Object?> parameters;

    setUp(() {
      final document = createOpenApiDocument(
        title: 'Example API',
        procedures: ProcedureMetadataRegistry([
          const ProcedureMetadata(
            rpcMethod: 'todo.page',
            controllerNamespace: 'todo',
            methodName: 'page',
            path: RestProcedureMetadata(method: 'GET', path: '/todos/:list'),
            inputTypeCode: 'TodoPageQueryDto',
            outputTypeCode: 'int',
            parameters: [
              ProcedureParameterMetadata(
                parameterName: 'list',
                wireName: 'list',
                source: ProcedureParameterSourceKind.path,
                typeCode: 'String',
                required: false,
              ),
              ProcedureParameterMetadata(
                parameterName: 'limit',
                wireName: 'limit',
                source: ProcedureParameterSourceKind.query,
                typeCode: 'int',
                required: false,
                constraints: DtoFieldConstraints(min: 1, max: 100),
                defaultValue: 20,
              ),
              ProcedureParameterMetadata(
                parameterName: 'tenant',
                wireName: 'x-tenant',
                source: ProcedureParameterSourceKind.header,
                typeCode: 'String?',
                required: true,
              ),
            ],
          ),
        ]),
        schemas: DtoSchemaRegistry(const []),
      );
      final paths = document['paths'] as Map<String, Object?>;
      final operation =
          (paths['/todos/{list}'] as Map<String, Object?>)['get']
              as Map<String, Object?>;
      parameters = operation['parameters'] as List<Object?>;
    });

    test('When a field has a default Then it is optional and documented', () {
      expect(parameters[1], {
        'name': 'limit',
        'in': 'query',
        'required': false,
        'schema': {
          'type': 'integer',
          'format': 'int64',
          'minimum': 1,
          'maximum': 100,
          'default': 20,
        },
        'x-rpc-parameter': 'limit',
        'x-rpc-method': 'todo.page',
      });
    });

    test('When the DTO requires a nullable field Then it is required', () {
      expect((parameters[2] as Map<String, Object?>)['required'], isTrue);
    });

    test('When a path parameter is marked optional Then it stays required', () {
      expect((parameters[0] as Map<String, Object?>)['required'], isTrue);
    });
  });

  group('Given REST metadata paths and the core route grammar', () {
    ProcedureMetadataRegistry restAt(String path) => ProcedureMetadataRegistry([
      ProcedureMetadata(
        rpcMethod: 'item.get',
        controllerNamespace: 'item',
        methodName: 'get',
        path: RestProcedureMetadata(method: 'GET', path: path),
        outputTypeCode: 'String',
      ),
    ]);

    ProcedureMetadata rest(String rpcMethod, String method, String path) =>
        ProcedureMetadata(
          rpcMethod: rpcMethod,
          controllerNamespace: 'item',
          methodName: rpcMethod,
          path: RestProcedureMetadata(method: method, path: path),
          outputTypeCode: 'String',
        );

    JsonObject build(List<ProcedureMetadata> procedures) =>
        createOpenApiDocument(
          title: 'API',
          procedures: ProcedureMetadataRegistry(procedures),
          schemas: DtoSchemaRegistry(const []),
        );

    test('When a path has a trailing slash then the key drops it', () {
      final document = createOpenApiDocument(
        title: 'API',
        procedures: restAt('/teams/:teamId/items/:id/'),
        schemas: DtoSchemaRegistry(const []),
      );

      expect((document['paths'] as Map<String, Object?>).keys, [
        '/teams/{teamId}/items/{id}',
      ]);
    });

    test('When routes differ only in empty segments then they share a key', () {
      final document = build([
        rest('item.get', 'GET', '/items/:id'),
        rest('item.update', 'PUT', '/items//:id/'),
      ]);

      final paths = document['paths'] as Map<String, Object?>;
      expect(paths.keys, ['/items/{id}']);
      expect((paths['/items/{id}'] as Map).keys, ['get', 'put']);
    });

    test('When routes of one shape name a parameter differently then '
        'building throws naming both', () {
      expect(
        () => build([
          rest('item.get', 'GET', '/items/:id'),
          rest('item.update', 'POST', '/items/:itemId'),
        ]),
        throwsA(
          isA<ArgumentError>().having(
            (e) => e.message,
            'message',
            allOf(
              contains('"item.get" (/items/:id)'),
              contains('"item.update" (/items/:itemId)'),
              contains('/items/{id}'),
            ),
          ),
        ),
      );
    });

    test('When a literal stands where another route has a parameter then '
        'they get separate keys', () {
      final document = build([
        rest('item.get', 'GET', '/items/:id'),
        rest('item.fresh', 'GET', '/items/new'),
      ]);

      expect((document['paths'] as Map<String, Object?>).keys, [
        '/items/new',
        '/items/{id}',
      ]);
    });

    test('When two procedures map one method on one shape then building '
        'throws', () {
      expect(
        () => build([
          rest('item.get', 'GET', '/items/:id'),
          rest('item.find', 'GET', '/items/:id/'),
        ]),
        throwsA(
          isA<ArgumentError>().having(
            (e) => e.message,
            'message',
            contains('both map GET /items/:'),
          ),
        ),
      );
    });

    test('When a path breaks the grammar then building throws the core '
        'error naming the procedure', () {
      expect(
        () => createOpenApiDocument(
          title: 'API',
          procedures: restAt('/a/:id?'),
          schemas: DtoSchemaRegistry(const []),
        ),
        throwsA(
          isA<RestRouteTemplateException>()
              .having((e) => e.template, 'template', '/a/:id?')
              .having((e) => e.message, 'message', contains('item.get')),
        ),
      );
    });
  });
}

const _userResponseDto = DtoSchemaMetadata(
  name: 'UserResponseDto',
  fields: [
    DtoFieldMetadata(
      wireName: 'id',
      type: DtoStringType(),
      constraints: DtoFieldConstraints(min: 1),
    ),
    DtoFieldMetadata(
      wireName: 'name',
      type: DtoStringType(),
      constraints: DtoFieldConstraints(min: 1),
    ),
  ],
);

/// A field input may omit, but not set to null.
DtoFieldMetadata _optional(
  String wireName,
  DtoFieldType type, [
  DtoFieldConstraints constraints = const DtoFieldConstraints(),
]) => DtoFieldMetadata(
  wireName: wireName,
  type: type,
  required: false,
  constraints: constraints,
);

Map<String, Object?> _componentSchemas(List<DtoSchemaMetadata> schemas) {
  final document = createOpenApiDocument(
    title: 'API',
    procedures: ProcedureMetadataRegistry(const []),
    schemas: DtoSchemaRegistry(schemas),
  );
  return (document['components'] as Map<String, Object?>)['schemas']
      as Map<String, Object?>;
}

Map<String, Object?> _componentProperties(
  List<DtoSchemaMetadata> schemas,
  String name,
) =>
    (_componentSchemas(schemas)[name] as Map<String, Object?>)['properties']
        as Map<String, Object?>;
