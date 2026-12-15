import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_openapi/dart_orpc_openapi.dart';
import 'package:test/test.dart';

final _registry = DtoSchemaRegistry(const [
  DtoSchemaMetadata.union(
    name: 'Shape',
    union: DtoUnionMetadata(
      discriminator: 'kind',
      variants: [
        DtoUnionVariant(value: 'circle', component: 'Circle'),
        DtoUnionVariant(value: 'square', component: 'Square'),
      ],
    ),
  ),
  DtoSchemaMetadata(
    name: 'Circle',
    fields: [
      DtoFieldMetadata(wireName: 'kind', type: DtoEnumType(['circle'])),
      DtoFieldMetadata(wireName: 'radius', type: DtoNumberType()),
    ],
  ),
  DtoSchemaMetadata(
    name: 'Square',
    fields: [
      DtoFieldMetadata(wireName: 'kind', type: DtoEnumType(['square'])),
      DtoFieldMetadata(wireName: 'side', type: DtoIntegerType()),
    ],
  ),
  DtoSchemaMetadata(
    name: 'CursorPageShape',
    typeCode: 'CursorPage<Shape>',
    fields: [
      DtoFieldMetadata(
        wireName: 'items',
        type: DtoListType(DtoObjectType('Shape')),
      ),
      DtoFieldMetadata(
        wireName: 'nextCursor',
        type: DtoStringType(),
        nullable: true,
        required: false,
      ),
    ],
  ),
]);

const _circle = {
  'type': 'object',
  'properties': {
    'kind': {
      'type': 'string',
      'enum': ['circle'],
    },
    'radius': {'type': 'number'},
  },
  'required': ['kind', 'radius'],
};

const _square = {
  'type': 'object',
  'properties': {
    'kind': {
      'type': 'string',
      'enum': ['square'],
    },
    'side': {'type': 'integer'},
  },
  'required': ['kind', 'side'],
};

void main() {
  group('Given a union DTO', () {
    test('When written as an OpenAPI component then it maps variants', () {
      final schema = JsonSchemaGenerator(
        _registry,
        style: JsonSchemaStyle.openApiComponent,
      ).dto('Shape');

      expect(schema, {
        'oneOf': [
          {r'$ref': '#/components/schemas/Circle'},
          {r'$ref': '#/components/schemas/Square'},
        ],
        'discriminator': {
          'propertyName': 'kind',
          'mapping': {
            'circle': '#/components/schemas/Circle',
            'square': '#/components/schemas/Square',
          },
        },
      });
    });

    test('When written self-contained then variants are definitions', () {
      final schema = JsonSchemaGenerator(_registry).dto('Shape');

      expect(schema, {
        'oneOf': [
          {r'$ref': r'#/$defs/Circle'},
          {r'$ref': r'#/$defs/Square'},
        ],
        r'$defs': {'Circle': _circle, 'Square': _square},
      });
    });

    test('When written inline then variants are expanded', () {
      final schema = JsonSchemaGenerator(
        _registry,
        style: JsonSchemaStyle.inline,
      ).dto('Shape');

      expect(schema, {
        'oneOf': [_circle, _square],
      });
    });
  });

  group('Given a generic DTO instance', () {
    test('When its type code is written then it is the instance schema', () {
      final generator = JsonSchemaGenerator(
        _registry,
        style: JsonSchemaStyle.openApiComponent,
      );

      expect(generator.type('CursorPage<Shape>'), {
        r'$ref': '#/components/schemas/CursorPageShape',
      });
      expect(generator.type('List<CursorPage<Shape>>'), {
        'type': 'array',
        'items': {r'$ref': '#/components/schemas/CursorPageShape'},
      });
    });

    test('When the procedure returns it then the output schema is it', () {
      const procedure = ProcedureMetadata(
        rpcMethod: 'shape.list',
        controllerNamespace: 'shape',
        methodName: 'list',
        outputTypeCode: 'CursorPage<Shape>',
      );

      final output = JsonSchemaGenerator(_registry).procedureOutput(procedure)!;

      expect(output['properties'], {
        'items': {
          'type': 'array',
          'items': {r'$ref': r'#/$defs/Shape'},
        },
        'nextCursor': {
          'type': ['string', 'null'],
        },
      });
      expect((output[r'$defs']! as Map).keys, ['Circle', 'Shape', 'Square']);
    });
  });

  test('Given a document with a union When built then it is a component', () {
    final document = createOpenApiDocument(
      procedures: ProcedureMetadataRegistry(const [
        ProcedureMetadata(
          rpcMethod: 'shape.area',
          controllerNamespace: 'shape',
          methodName: 'area',
          inputTypeCode: 'Shape',
          outputTypeCode: 'double',
          path: RestProcedureMetadata(method: 'POST', path: '/shapes/area'),
          parameters: [
            ProcedureParameterMetadata(
              parameterName: 'shape',
              wireName: 'shape',
              source: ProcedureParameterSourceKind.body,
              typeCode: 'Shape',
            ),
          ],
        ),
      ]),
      title: 'Shapes',
      schemas: _registry,
    );

    final components =
        (document['components']! as Map)['schemas']! as Map<String, Object?>;
    expect(components.keys, containsAll(['Shape', 'Circle', 'Square']));
    final operation =
        ((document['paths']! as Map)['/shapes/area']! as Map)['post']! as Map;
    expect(
      ((operation['requestBody']! as Map)['content']!
          as Map)['application/json'],
      {
        'schema': {r'$ref': '#/components/schemas/Shape'},
      },
    );
  });
}
