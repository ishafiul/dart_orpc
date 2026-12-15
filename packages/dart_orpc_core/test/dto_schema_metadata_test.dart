import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:test/test.dart';

const _address = DtoSchemaMetadata(
  name: 'AddressDto',
  fields: [
    DtoFieldMetadata(
      wireName: 'city',
      type: DtoStringType(),
      constraints: DtoFieldConstraints(min: 1, max: 80),
    ),
  ],
);

const _user = DtoSchemaMetadata(
  name: 'UserDto',
  fields: [
    DtoFieldMetadata(
      wireName: 'email',
      type: DtoStringType(),
      constraints: DtoFieldConstraints(format: DtoStringFormat.email),
    ),
    DtoFieldMetadata(
      wireName: 'nick_name',
      type: DtoStringType(),
      nullable: true,
      required: false,
      constraints: DtoFieldConstraints(pattern: r'^[a-z]+$', length: 8),
    ),
    DtoFieldMetadata(wireName: 'age', type: DtoIntegerType()),
    DtoFieldMetadata(wireName: 'score', type: DtoNumberType()),
    DtoFieldMetadata(wireName: 'active', type: DtoBooleanType()),
    DtoFieldMetadata(wireName: 'extra', type: DtoAnyType()),
    DtoFieldMetadata(wireName: 'address', type: DtoObjectType('AddressDto')),
    DtoFieldMetadata(
      wireName: 'tags',
      type: DtoListType(DtoStringType(), elementNullable: true),
    ),
    DtoFieldMetadata(wireName: 'counts', type: DtoMapType(DtoIntegerType())),
    DtoFieldMetadata(wireName: 'role', type: DtoEnumType(['admin', 'member'])),
    DtoFieldMetadata(
      wireName: 'checked',
      type: DtoStringType(),
      customValidation: true,
    ),
  ],
);

void main() {
  group('Given a DTO field declared with only a wire name and type', () {
    const field = DtoFieldMetadata(wireName: 'id', type: DtoIntegerType());

    test('When read then it is required and not nullable', () {
      expect(field.required, isTrue);
      expect(field.nullable, isFalse);
    });

    test('When read then it has no constraints or custom validation', () {
      expect(field.constraints.isEmpty, isTrue);
      expect(field.customValidation, isFalse);
    });
  });

  group('Given DTO metadata without an unknown-key mode', () {
    test('When read then unknown keys are stripped', () {
      expect(_address.unknownKeys, DtoUnknownKeys.strip);
    });

    test('When a mode is given then it is kept', () {
      const schema = DtoSchemaMetadata(
        name: 'StrictDto',
        fields: [],
        unknownKeys: DtoUnknownKeys.strict,
      );

      expect(schema.unknownKeys, DtoUnknownKeys.strict);
    });
  });

  group('Given DTO metadata covering every field type', () {
    test('When the types are matched then each case is reachable', () {
      final described = [
        for (final field in _user.fields) _describe(field.type),
      ];

      expect(described, [
        'string',
        'string',
        'integer',
        'number',
        'boolean',
        'any',
        'object AddressDto',
        'list of string (nullable elements)',
        'map of integer',
        'enum admin, member',
        'string',
      ]);
    });

    test('When constraints are read then they keep their values', () {
      final nickName = _user.fields[1].constraints;

      expect(nickName.pattern, r'^[a-z]+$');
      expect(nickName.length, 8);
      expect(nickName.isEmpty, isFalse);
      expect(_user.fields.first.constraints.format, DtoStringFormat.email);
      expect(_address.fields.single.constraints.min, 1);
      expect(_address.fields.single.constraints.max, 80);
    });
  });

  group('Given metadata built from mutable lists', () {
    late List<DtoFieldMetadata> fields;
    late List<Object> roles;
    late DtoSchemaMetadata schema;

    setUp(() {
      roles = ['admin'];
      fields = [
        const DtoFieldMetadata(wireName: 'id', type: DtoIntegerType()),
        DtoFieldMetadata(
          wireName: 'roles',
          type: DtoListType(DtoEnumType(roles)),
        ),
      ];
      schema = DtoSchemaMetadata(name: 'MutableDto', fields: fields);
      DtoSchemaRegistry([schema]);
    });

    test('When the fields list changes after registration then the schema '
        'keeps its validated fields', () {
      fields.add(const DtoFieldMetadata(wireName: 'id', type: DtoStringType()));

      expect(schema.fields.map((field) => field.wireName), ['id', 'roles']);
    });

    test('When enum values change after registration then the enum keeps '
        'its validated values', () {
      roles.add('member');

      final type = schema.fields.last.type as DtoListType;
      expect((type.element as DtoEnumType).values, ['admin']);
    });

    test('When the exposed collections are mutated then it fails', () {
      final type = schema.fields.last.type as DtoListType;

      expect(
        () => schema.fields.add(
          const DtoFieldMetadata(wireName: 'x', type: DtoStringType()),
        ),
        throwsUnsupportedError,
      );
      expect(
        () => (type.element as DtoEnumType).values.add('x'),
        throwsUnsupportedError,
      );
    });
  });

  group('Given a DtoSchemaRegistry', () {
    late DtoSchemaRegistry registry;

    setUp(() {
      registry = DtoSchemaRegistry(const [_address, _user]);
    });

    test('When indexed then schemas are found by name', () {
      expect(registry['UserDto'], same(_user));
      expect(registry['MissingDto'], isNull);
    });

    test('When listed then names keep registration order', () {
      expect(registry.names, ['AddressDto', 'UserDto']);
      expect(registry.schemas, [_address, _user]);
    });

    test('When two different schemas share a name then construction fails', () {
      expect(
        () => DtoSchemaRegistry(const [
          _user,
          DtoSchemaMetadata(
            name: 'UserDto',
            fields: [DtoFieldMetadata(wireName: 'id', type: DtoStringType())],
          ),
        ]),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            'Duplicate DTO schema "UserDto".',
          ),
        ),
      );
    });

    test(
      'When modules contribute the same const schema then it is kept once',
      () {
        // Each module emits the literal of a DTO it uses, and Dart
        // canonicalizes identical const literals to one instance.
        const fromCart = DtoSchemaMetadata(
          name: 'OutOfStockDto',
          fields: [DtoFieldMetadata(wireName: 'sku', type: DtoStringType())],
        );
        const fromOrder = DtoSchemaMetadata(
          name: 'OutOfStockDto',
          fields: [DtoFieldMetadata(wireName: 'sku', type: DtoStringType())],
        );

        final composed = DtoSchemaRegistry(const [fromCart, _user, fromOrder]);

        expect(composed.names, ['OutOfStockDto', 'UserDto']);
        expect(composed['OutOfStockDto'], same(fromCart));
      },
    );

    test('When one schema repeats a wire name then construction fails', () {
      expect(
        () => DtoSchemaRegistry(const [
          DtoSchemaMetadata(
            name: 'BrokenDto',
            fields: [
              DtoFieldMetadata(wireName: 'id', type: DtoIntegerType()),
              DtoFieldMetadata(wireName: 'id', type: DtoStringType()),
            ],
          ),
        ]),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            'Duplicate wire name "id" in DTO schema "BrokenDto".',
          ),
        ),
      );
    });

    test('When a schema refers to an unregistered DTO then it is accepted', () {
      final local = DtoSchemaRegistry(const [
        DtoSchemaMetadata(
          name: 'OrderDto',
          fields: [
            DtoFieldMetadata(
              wireName: 'customer',
              type: DtoObjectType('ImportedCustomerDto'),
            ),
          ],
        ),
      ]);

      expect(local.names, ['OrderDto']);
    });
  });

  group('Given a union DTO schema', () {
    const shape = DtoSchemaMetadata.union(
      name: 'Shape',
      union: DtoUnionMetadata(
        discriminator: 'kind',
        variants: [
          DtoUnionVariant(value: 'circle', component: 'Circle'),
          DtoUnionVariant(value: 'square', component: 'Square'),
        ],
      ),
    );

    test('When indexed then it has variants and no fields', () {
      final registry = DtoSchemaRegistry(const [shape]);

      final union = registry['Shape']!.union!;
      expect(registry['Shape']!.fields, isEmpty);
      expect(union.discriminator, 'kind');
      expect(
        [for (final variant in union.variants) variant.value],
        ['circle', 'square'],
      );
    });

    test('When a plain schema is indexed then it is not a union', () {
      expect(DtoSchemaRegistry(const [_address])['AddressDto']!.union, isNull);
    });

    test('When two variants share a value then construction fails', () {
      expect(
        () => DtoSchemaRegistry(const [
          DtoSchemaMetadata.union(
            name: 'Shape',
            union: DtoUnionMetadata(
              discriminator: 'kind',
              variants: [
                DtoUnionVariant(value: 'circle', component: 'Circle'),
                DtoUnionVariant(value: 'circle', component: 'Disc'),
              ],
            ),
          ),
        ]),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            'Duplicate discriminator value "circle" in union DTO schema '
                '"Shape".',
          ),
        ),
      );
    });

    test('When a union has no variants then construction fails', () {
      expect(
        () => DtoSchemaRegistry(const [
          DtoSchemaMetadata.union(
            name: 'Shape',
            union: DtoUnionMetadata(discriminator: 'kind', variants: []),
          ),
        ]),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            'Union DTO schema "Shape" has no variants.',
          ),
        ),
      );
    });

    test('When the variant list changes later then the snapshot is kept', () {
      final variants = [
        const DtoUnionVariant(value: 'circle', component: 'Circle'),
      ];
      final schema = DtoSchemaMetadata.union(
        name: 'Shape',
        union: DtoUnionMetadata(discriminator: 'kind', variants: variants),
      );
      DtoSchemaRegistry([schema]);

      variants.add(const DtoUnionVariant(value: 'square', component: 'Square'));

      expect(schema.union!.variants, hasLength(1));
    });
  });

  group('Given a generic DTO instance with a type code', () {
    const page = DtoSchemaMetadata(
      name: 'CursorPageAddressDto',
      typeCode: 'CursorPage<AddressDto>',
      fields: [
        DtoFieldMetadata(
          wireName: 'items',
          type: DtoListType(DtoObjectType('AddressDto')),
        ),
      ],
    );

    test('When looked up by type code then the instance is found', () {
      final registry = DtoSchemaRegistry(const [_address, page]);

      expect(registry.forTypeCode('CursorPage<AddressDto>'), same(page));
      expect(registry.forTypeCode('AddressDto'), same(_address));
      expect(registry.forTypeCode('CursorPage<UserDto>'), isNull);
      expect(registry['CursorPageAddressDto'], same(page));
    });

    test('When two schemas share a type code then construction fails', () {
      expect(
        () => DtoSchemaRegistry(const [
          page,
          DtoSchemaMetadata(
            name: 'OtherPage',
            typeCode: 'CursorPage<AddressDto>',
            fields: [],
          ),
        ]),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            'Duplicate DTO schema type code "CursorPage<AddressDto>".',
          ),
        ),
      );
    });
  });
}

String _describe(DtoFieldType type) => switch (type) {
  DtoStringType() => 'string',
  DtoIntegerType() => 'integer',
  DtoNumberType() => 'number',
  DtoBooleanType() => 'boolean',
  DtoAnyType() => 'any',
  DtoObjectType(:final component) => 'object $component',
  DtoListType(:final element, :final elementNullable) =>
    'list of ${_describe(element)}'
        '${elementNullable ? ' (nullable elements)' : ''}',
  DtoMapType(:final value, :final valueNullable) =>
    'map of ${_describe(value)}${valueNullable ? ' (nullable values)' : ''}',
  DtoEnumType(:final values) => 'enum ${values.join(', ')}',
  DtoFileType(:final maxBytes) => 'file up to $maxBytes bytes',
};
