import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_openapi/dart_orpc_openapi.dart';
import 'package:test/test.dart';

void main() {
  late DtoSchemaRegistry registry;

  setUp(() {
    registry = DtoSchemaRegistry(const [
      DtoSchemaMetadata(
        name: 'OrderDto',
        unknownKeys: DtoUnknownKeys.strict,
        fields: [
          DtoFieldMetadata(
            wireName: 'note',
            type: DtoStringType(),
            nullable: true,
            required: false,
            constraints: DtoFieldConstraints(max: 200),
          ),
          DtoFieldMetadata(
            wireName: 'lines',
            type: DtoListType(DtoObjectType('LineDto')),
            constraints: DtoFieldConstraints(min: 1),
          ),
          DtoFieldMetadata(
            wireName: 'status',
            type: DtoEnumType(['open', 'paid']),
            nullable: true,
          ),
          DtoFieldMetadata(
            wireName: 'coupon',
            type: DtoStringType(),
            customValidation: true,
          ),
        ],
      ),
      DtoSchemaMetadata(
        name: 'LineDto',
        fields: [
          DtoFieldMetadata(wireName: 'sku', type: DtoStringType()),
          DtoFieldMetadata(
            wireName: 'product',
            type: DtoObjectType('ProductDto'),
            nullable: true,
          ),
        ],
      ),
      DtoSchemaMetadata(
        name: 'ProductDto',
        fields: [
          DtoFieldMetadata(
            wireName: 'tags',
            type: DtoListType(DtoStringType(), elementNullable: true),
          ),
        ],
      ),
      DtoSchemaMetadata(
        name: 'CategoryDto',
        fields: [
          DtoFieldMetadata(
            wireName: 'children',
            type: DtoListType(DtoObjectType('CategoryDto')),
          ),
        ],
      ),
    ]);
  });

  group('Given the OpenAPI component style', () {
    late JsonSchemaGenerator generator;

    setUp(() {
      generator = JsonSchemaGenerator(
        registry,
        style: JsonSchemaStyle.openApiComponent,
      );
    });

    test('When a DTO is written then nested DTOs are component refs', () {
      final line = generator.dto('LineDto');

      expect(line, {
        'type': 'object',
        'properties': {
          'product': {
            'allOf': [
              {r'$ref': '#/components/schemas/ProductDto'},
            ],
            'nullable': true,
          },
          'sku': {'type': 'string'},
        },
        'required': ['product', 'sku'],
      });
    });

    test('When a field is nullable then it carries nullable true', () {
      final properties = generator.dto('OrderDto')['properties'] as JsonObject;

      expect(properties['note'], {
        'type': 'string',
        'maxLength': 200,
        'nullable': true,
      });
      expect(properties['status'], {
        'type': 'string',
        'enum': ['open', 'paid', null],
        'nullable': true,
      });
    });

    test('When a field has custom validation then the extension marks it', () {
      final properties = generator.dto('OrderDto')['properties'] as JsonObject;

      expect(properties['coupon'], {
        'type': 'string',
        'x-dart-orpc-custom-validation': true,
      });
    });

    test('When a DTO type code is written then it is a component ref', () {
      expect(generator.type('OrderDto'), {
        r'$ref': '#/components/schemas/OrderDto',
      });
    });
  });

  group('Given the self-contained style', () {
    late JsonSchemaGenerator generator;

    setUp(() {
      generator = JsonSchemaGenerator(registry);
    });

    test('When a DTO is written then every DTO it reaches is under \$defs', () {
      final order = generator.dto('OrderDto');

      expect(order['type'], 'object');
      expect(order['additionalProperties'], isFalse);
      expect((order['properties'] as JsonObject)['lines'], {
        'type': 'array',
        'items': {r'$ref': r'#/$defs/LineDto'},
        'minItems': 1,
      });
      expect((order[r'$defs'] as JsonObject).keys, ['LineDto', 'ProductDto']);
    });

    test('When a field is nullable then its type also accepts null', () {
      final order = generator.dto('OrderDto');
      final properties = order['properties'] as JsonObject;
      final line = (order[r'$defs'] as JsonObject)['LineDto'] as JsonObject;

      expect(properties['note'], {
        'type': ['string', 'null'],
        'maxLength': 200,
      });
      expect(properties['status'], {
        'anyOf': [
          {
            'type': 'string',
            'enum': ['open', 'paid'],
          },
          {'type': 'null'},
        ],
      });
      expect((line['properties'] as JsonObject)['product'], {
        'anyOf': [
          {r'$ref': r'#/$defs/ProductDto'},
          {'type': 'null'},
        ],
      });
    });

    test('When list elements are nullable then the items accept null', () {
      final product = generator.dto('ProductDto');

      expect((product['properties'] as JsonObject)['tags'], {
        'type': 'array',
        'items': {
          'type': ['string', 'null'],
        },
      });
    });

    test('When a field has custom validation then no extension is written', () {
      final properties = generator.dto('OrderDto')['properties'] as JsonObject;

      expect(properties['coupon'], {'type': 'string'});
    });

    test(
      'When a DTO refers to itself then the reference resolves in \$defs',
      () {
        final category = generator.dto('CategoryDto');

        expect((category['properties'] as JsonObject)['children'], {
          'type': 'array',
          'items': {r'$ref': r'#/$defs/CategoryDto'},
        });
        expect((category[r'$defs'] as JsonObject).keys, ['CategoryDto']);
      },
    );

    test('When a DTO reaches no other DTO then it has no \$defs', () {
      expect(generator.dto('ProductDto'), isNot(contains(r'$defs')));
    });

    test('When a DTO type code is written then the root is the object', () {
      expect(generator.type('ProductDto'), generator.dto('ProductDto'));
    });

    test('When a nullable DTO type code is written then the root accepts '
        'null', () {
      final schema = generator.type('LineDto?');

      expect(schema['type'], ['object', 'null']);
      expect(schema['required'], ['product', 'sku']);
      expect((schema[r'$defs'] as JsonObject).keys, ['ProductDto']);
    });

    test('When a list of DTOs is written then \$defs sits on the root', () {
      expect(generator.type('List<ProductDto>'), {
        'type': 'array',
        'items': {r'$ref': r'#/$defs/ProductDto'},
        r'$defs': {'ProductDto': generator.dto('ProductDto')},
      });
    });

    test('When a field refers to an unregistered DTO then it throws', () {
      final generator = JsonSchemaGenerator(
        DtoSchemaRegistry(const [
          DtoSchemaMetadata(
            name: 'Broken',
            fields: [
              DtoFieldMetadata(wireName: 'x', type: DtoObjectType('Missing')),
            ],
          ),
        ]),
      );

      expect(() => generator.dto('Broken'), throwsArgumentError);
    });
  });

  group('Given the inline style', () {
    late JsonSchemaGenerator generator;

    setUp(() {
      generator = JsonSchemaGenerator(registry, style: JsonSchemaStyle.inline);
    });

    test('When a DTO is written then nested DTOs are expanded in place', () {
      final order = generator.dto('OrderDto');
      final lines = (order['properties'] as JsonObject)['lines'] as JsonObject;
      final line = lines['items'] as JsonObject;
      final product = (line['properties'] as JsonObject)['product'];

      expect(order, isNot(contains(r'$defs')));
      expect(line['type'], 'object');
      expect(product, {
        ...generator.dto('ProductDto'),
        'type': ['object', 'null'],
      });
    });

    test('When a DTO refers to itself then it throws naming the cycle', () {
      expect(
        () => generator.dto('CategoryDto'),
        throwsA(
          isA<ArgumentError>().having(
            (error) => error.message,
            'message',
            contains('CategoryDto -> CategoryDto'),
          ),
        ),
      );
    });
  });

  group('Given type codes', () {
    late JsonSchemaGenerator generator;

    setUp(() {
      generator = JsonSchemaGenerator(registry);
    });

    test('When they are scalars then they map to JSON types', () {
      expect(generator.type('String'), {'type': 'string'});
      expect(generator.type('int'), {'type': 'integer'});
      expect(generator.type('double'), {'type': 'number'});
      expect(generator.type('num'), {'type': 'number'});
      expect(generator.type('bool'), {'type': 'boolean'});
      expect(generator.type('Object?'), <String, Object?>{});
      expect(generator.type('JsonObject'), {'type': 'object'});
    });

    test('When they nest generics then each argument is written', () {
      expect(generator.type('Map<String, List<int?>>'), {
        'type': 'object',
        'additionalProperties': {
          'type': 'array',
          'items': {
            'type': ['integer', 'null'],
          },
        },
      });
      expect(generator.type('Map<String, Object?>'), {'type': 'object'});
    });

    test('When the name is unknown then it falls back to an object', () {
      expect(generator.type('SomethingElse'), {'type': 'object'});
    });

    test('When it is Null then the schema accepts only null', () {
      expect(generator.type('Null'), {'type': 'null'});
      expect(
        JsonSchemaGenerator(
          registry,
          style: JsonSchemaStyle.openApiComponent,
        ).type('Null'),
        {'nullable': true},
      );
    });
  });

  group('Given strict mode', () {
    late JsonSchemaGenerator generator;

    setUp(() {
      generator = JsonSchemaGenerator(registry, strict: true);
    });

    test('When a type code is unknown Then it throws naming it', () {
      expect(
        () => generator.type('MissingDto'),
        throwsA(
          isA<ArgumentError>()
              .having(
                (error) => error.invalidValue,
                'invalidValue',
                'MissingDto',
              )
              .having((error) => error.message, 'message', contains('@luthor')),
        ),
      );
    });

    test('When an unknown type is nested or nullable Then it throws', () {
      expect(() => generator.type('MissingDto?'), throwsArgumentError);
      expect(() => generator.type('List<MissingDto>'), throwsArgumentError);
      expect(
        () => generator.type('Map<String, MissingDto>'),
        throwsArgumentError,
      );
    });

    test('When types are JSON types or DTOs Then they are written', () {
      expect(generator.type('JsonObject'), {'type': 'object'});
      expect(generator.type('Object?'), <String, Object?>{});
      expect(generator.type('Null'), {'type': 'null'});
      expect(generator.type('List<int>'), {
        'type': 'array',
        'items': {'type': 'integer'},
      });
      expect(generator.type('ProductDto'), generator.dto('ProductDto'));
    });

    test('When a procedure input is unknown Then it throws', () {
      const procedure = ProcedureMetadata(
        rpcMethod: 'cart.add',
        controllerNamespace: 'cart',
        methodName: 'add',
        inputTypeCode: 'AddToCartDto',
        outputTypeCode: 'void',
      );

      expect(() => generator.procedureInput(procedure), throwsArgumentError);
    });

    test('When a parameter type is unknown Then it throws', () {
      expect(
        () => generator.parameter(
          const ProcedureParameterMetadata(
            parameterName: 'filter',
            wireName: 'filter',
            source: ProcedureParameterSourceKind.query,
            typeCode: 'MissingDto',
          ),
        ),
        throwsArgumentError,
      );
    });

    test(
      'When an OpenAPI DTO field refers to a missing DTO Then it throws',
      () {
        final dangling = DtoSchemaRegistry(const [
          DtoSchemaMetadata(
            name: 'CartDto',
            fields: [
              DtoFieldMetadata(
                wireName: 'item',
                type: DtoObjectType('MissingDto'),
              ),
            ],
          ),
        ]);

        expect(
          JsonSchemaGenerator(
            dangling,
            style: JsonSchemaStyle.openApiComponent,
          ).dto('CartDto'),
          containsPair('properties', {
            'item': {r'$ref': '#/components/schemas/MissingDto'},
          }),
        );
        expect(
          () => JsonSchemaGenerator(
            dangling,
            style: JsonSchemaStyle.openApiComponent,
            strict: true,
          ).dto('CartDto'),
          throwsArgumentError,
        );
      },
    );
  });

  group('Given REST parameter metadata', () {
    JsonObject schemaOf(
      String typeCode, {
      DtoFieldType? valueType,
      DtoStringFormat? format,
    }) => JsonSchemaGenerator(registry).parameter(
      ProcedureParameterMetadata(
        parameterName: 'value',
        wireName: 'value',
        source: ProcedureParameterSourceKind.query,
        typeCode: typeCode,
        valueType: valueType,
        format: format,
      ),
    );

    test('When it has only a type code Then the schema is not nullable', () {
      expect(schemaOf('int?'), {'type': 'integer'});
    });

    test('When it is an enum Then the schema lists its JSON values', () {
      expect(
        schemaOf('Status', valueType: const DtoEnumType(['open', 'done'])),
        {
          'type': 'string',
          'enum': ['open', 'done'],
        },
      );
    });

    test('When it is a DateTime Then the schema is a date-time string', () {
      expect(
        schemaOf(
          'DateTime?',
          valueType: const DtoStringType(),
          format: DtoStringFormat.dateTime,
        ),
        {'type': 'string', 'format': 'date-time'},
      );
    });

    test('When it is a list Then the format applies to each element', () {
      expect(
        schemaOf(
          'List<DateTime>',
          valueType: const DtoListType(DtoStringType()),
          format: DtoStringFormat.dateTime,
        ),
        {
          'type': 'array',
          'items': {'type': 'string', 'format': 'date-time'},
        },
      );
    });
  });

  group('Given REST parameter metadata from a DTO field', () {
    JsonObject schemaOf(
      String typeCode, {
      DtoFieldType? valueType,
      DtoFieldConstraints constraints = const DtoFieldConstraints(),
      Object? defaultValue,
    }) => JsonSchemaGenerator(registry).parameter(
      ProcedureParameterMetadata(
        parameterName: 'value',
        wireName: 'value',
        source: ProcedureParameterSourceKind.query,
        typeCode: typeCode,
        valueType: valueType,
        required: false,
        constraints: constraints,
        defaultValue: defaultValue,
      ),
    );

    test('When it has constraints and a default Then the schema has both', () {
      expect(
        schemaOf(
          'int',
          constraints: const DtoFieldConstraints(min: 1, max: 100),
          defaultValue: 20,
        ),
        {'type': 'integer', 'minimum': 1, 'maximum': 100, 'default': 20},
      );
    });

    test('When a string has a pattern Then the schema keeps it', () {
      expect(
        schemaOf(
          'String',
          constraints: const DtoFieldConstraints(max: 8, pattern: '^[a-z]+\$'),
        ),
        {'type': 'string', 'maxLength': 8, 'pattern': '^[a-z]+\$'},
      );
    });

    test('When it is a list Then its size limits apply to the array', () {
      expect(
        schemaOf(
          'List<String>',
          valueType: const DtoListType(DtoStringType()),
          constraints: const DtoFieldConstraints(min: 1),
          defaultValue: const ['a'],
        ),
        {
          'type': 'array',
          'items': {'type': 'string'},
          'minItems': 1,
          'default': ['a'],
        },
      );
    });
  });

  group('Given a DTO field with a default', () {
    test('When its schema is written Then it documents the default', () {
      final generator = JsonSchemaGenerator(
        DtoSchemaRegistry(const [
          DtoSchemaMetadata(
            name: 'PageDto',
            fields: [
              DtoFieldMetadata(
                wireName: 'limit',
                type: DtoIntegerType(),
                required: false,
                constraints: DtoFieldConstraints(min: 1, max: 100),
                defaultValue: 20,
              ),
              DtoFieldMetadata(
                wireName: 'sort',
                type: DtoEnumType(['asc', 'desc']),
                required: false,
                defaultValue: 'asc',
              ),
            ],
          ),
        ]),
      );

      expect(generator.dto('PageDto'), {
        'type': 'object',
        'properties': {
          'limit': {
            'type': 'integer',
            'minimum': 1,
            'maximum': 100,
            'default': 20,
          },
          'sort': {
            'type': 'string',
            'enum': ['asc', 'desc'],
            'default': 'asc',
          },
        },
      });
    });
  });

  group('Given procedure metadata', () {
    late JsonSchemaGenerator generator;

    setUp(() {
      generator = JsonSchemaGenerator(registry);
    });

    test('When the procedure takes input then its input schema is the DTO', () {
      const procedure = ProcedureMetadata(
        rpcMethod: 'order.create',
        controllerNamespace: 'order',
        methodName: 'create',
        inputTypeCode: 'OrderDto',
        outputTypeCode: 'void',
      );

      expect(generator.procedureInput(procedure), generator.dto('OrderDto'));
      expect(generator.procedureOutput(procedure), isNull);
    });

    test('When the procedure is a stream then the output is its events', () {
      const procedure = ProcedureMetadata(
        rpcMethod: 'product.watch',
        controllerNamespace: 'product',
        methodName: 'watch',
        kind: RpcProcedureKind.serverStream,
        outputTypeCode: 'ProductDto',
      );

      expect(generator.procedureInput(procedure), isNull);
      expect(generator.procedureOutput(procedure), generator.dto('ProductDto'));
    });
  });

  group('Given a string field with text rules', () {
    JsonObject schemaOf(
      DtoFieldConstraints constraints, {
      JsonSchemaStyle style = JsonSchemaStyle.selfContained,
    }) {
      final schema = JsonSchemaGenerator(
        DtoSchemaRegistry([
          DtoSchemaMetadata(
            name: 'A',
            fields: [
              DtoFieldMetadata(
                wireName: 'a',
                type: const DtoStringType(),
                constraints: constraints,
              ),
            ],
          ),
        ]),
        style: style,
      ).dto('A');
      return (schema['properties'] as JsonObject)['a'] as JsonObject;
    }

    for (final (format, keywords) in [
      (DtoStringFormat.url, {'format': 'uri'}),
      (DtoStringFormat.ipv4, {'format': 'ipv4'}),
      (DtoStringFormat.ipv6, {'format': 'ipv6'}),
      (
        DtoStringFormat.ip,
        {
          'anyOf': [
            {'format': 'ipv4'},
            {'format': 'ipv6'},
          ],
        },
      ),
      (DtoStringFormat.cuid, {'pattern': r'^[cC][^\s-]{8,}$'}),
      (DtoStringFormat.cuid2, {'pattern': r'^[a-z][a-z0-9]*$'}),
      (DtoStringFormat.binary, {'format': 'binary'}),
    ]) {
      test('When it is ${format.name} Then the schema says so', () {
        expect(schemaOf(DtoFieldConstraints(format: format)), {
          'type': 'string',
          ...keywords,
        });
      });
    }

    test('When it is emoji Then only OpenAPI gets the unregistered format', () {
      const emoji = DtoFieldConstraints(format: DtoStringFormat.emoji);

      expect(schemaOf(emoji), {'type': 'string'});
      expect(schemaOf(emoji, style: JsonSchemaStyle.openApiComponent), {
        'type': 'string',
        'format': 'emoji',
      });
    });

    test('When it has affixes Then they are escaped patterns', () {
      expect(
        schemaOf(
          const DtoFieldConstraints(
            startsWith: 'a.',
            endsWith: r'$',
            contains: '+',
          ),
        ),
        {
          'type': 'string',
          'pattern': r'^a\.',
          'allOf': [
            {'pattern': r'\$$'},
            {'pattern': r'\+'},
          ],
        },
      );
    });

    test('When its schemes are limited Then any case of them matches', () {
      final pattern = RegExp(
        schemaOf(
              const DtoFieldConstraints(
                format: DtoStringFormat.url,
                allowedSchemes: ['https', 'git+ssh'],
              ),
            )['pattern']!
            as String,
      );

      expect(pattern.hasMatch('HTTPS://a.dev'), isTrue);
      expect(pattern.hasMatch('git+ssh://a.dev'), isTrue);
      expect(pattern.hasMatch('http://a.dev'), isFalse);
      expect(pattern.hasMatch('xhttps://a.dev'), isFalse);
    });
  });

  test('Given an unknown DTO name When it is written then it throws', () {
    expect(
      () => JsonSchemaGenerator(registry).dto('Nope'),
      throwsArgumentError,
    );
  });
}
