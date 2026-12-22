import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_luthor/dart_orpc_luthor.dart';
import 'package:test/test.dart';

const _shape = DtoSchemaMetadata.union(
  name: 'Shape',
  union: DtoUnionMetadata(
    discriminator: 'kind',
    variants: [
      DtoUnionVariant(value: 'circle', component: 'Circle'),
      DtoUnionVariant(value: 'square', component: 'Square'),
    ],
  ),
);

const _circle = DtoSchemaMetadata(
  name: 'Circle',
  fields: [
    DtoFieldMetadata(wireName: 'kind', type: DtoEnumType(['circle'])),
    DtoFieldMetadata(
      wireName: 'radius',
      type: DtoNumberType(),
      constraints: DtoFieldConstraints(min: 0),
    ),
  ],
);

const _square = DtoSchemaMetadata(
  name: 'Square',
  fields: [
    DtoFieldMetadata(wireName: 'kind', type: DtoEnumType(['square'])),
    DtoFieldMetadata(wireName: 'side', type: DtoIntegerType()),
    DtoFieldMetadata(
      wireName: 'tag',
      type: DtoObjectType('TagDto'),
      nullable: true,
      required: false,
    ),
  ],
);

const _page = DtoSchemaMetadata(
  name: 'CursorPageShape',
  typeCode: 'CursorPage<Shape>',
  fields: [
    DtoFieldMetadata(
      wireName: 'items',
      type: DtoListType(DtoObjectType('Shape')),
      constraints: DtoFieldConstraints(max: 2),
    ),
    DtoFieldMetadata(
      wireName: 'nextCursor',
      type: DtoStringType(),
      nullable: true,
      required: false,
    ),
  ],
);

const _profile = DtoSchemaMetadata(
  name: 'Profile',
  unknownKeys: DtoUnknownKeys.strict,
  fields: [
    DtoFieldMetadata(
      wireName: 'email',
      type: DtoStringType(),
      constraints: DtoFieldConstraints(format: DtoStringFormat.email),
    ),
    DtoFieldMetadata(
      wireName: 'handle',
      type: DtoStringType(),
      constraints: DtoFieldConstraints(min: 2, max: 4, pattern: r'^[a-z]+$'),
    ),
    DtoFieldMetadata(wireName: 'role', type: DtoEnumType(['admin', 'member'])),
    DtoFieldMetadata(
      wireName: 'scores',
      type: DtoMapType(DtoIntegerType(), valueNullable: true),
    ),
    DtoFieldMetadata(
      wireName: 'aliases',
      type: DtoListType(DtoStringType(), elementNullable: true),
      constraints: DtoFieldConstraints(min: 1),
    ),
    DtoFieldMetadata(wireName: 'active', type: DtoBooleanType()),
    DtoFieldMetadata(wireName: 'extra', type: DtoAnyType(), required: false),
  ],
);

/// A schema luthor_generator wrote, with a rule metadata can't describe.
final _tagSchema = l.schema({
  'label': l.string().custom((label) => label != 'forbidden').required(),
});

final _registry = DtoSchemaRegistry(const [
  _shape,
  _circle,
  _square,
  _page,
  _profile,
]);

Map<String, Object?> _identity(Map<String, Object?> json) => json;

const _validProfile = <String, Object?>{
  'email': 'dev@example.com',
  'handle': 'dev',
  'role': 'admin',
  'scores': {'a': 1, 'b': null},
  'aliases': ['d', null],
  'active': true,
};

void main() {
  late LuthorDtoValidators validators;

  setUp(() {
    validators = LuthorDtoValidators(
      _registry,
      schemas: {'TagDto': _tagSchema},
    );
  });

  List<String> issuesOf(ValidationResult<Object?> result) => switch (result) {
    ValidationFailure(:final issues) => [
      for (final issue in issues) '${issue.path.join('.')}:${issue.code.name}',
    ],
    ValidationSuccess() => const [],
  };

  group('Given a union DTO', () {
    test('When a variant is valid then it decodes with the discriminator', () {
      final result = validators.validate('Shape', {
        'kind': 'circle',
        'radius': 2,
        'unknown': true,
      }, fromJson: _identity);

      expect(result, isA<ValidationSuccess<Map<String, Object?>>>());
      expect((result as ValidationSuccess).data, {
        'kind': 'circle',
        'radius': 2,
      });
    });

    test('When the discriminator is missing then it is required', () {
      final result = validators.validateJson('Shape', {'radius': 2});

      expect(issuesOf(result), ['kind:required']);
    });

    test('When the discriminator names no variant then it is rejected', () {
      final result = validators.validateJson('Shape', {'kind': 'hexagon'});

      final failure = result as ValidationFailure;
      expect(issuesOf(result), ['kind:notOneOf']);
      expect(
        failure.issues.single.message,
        'kind must be one of: circle, square',
      );
    });

    test('When the value is not an object then it is the wrong type', () {
      expect(issuesOf(validators.validateJson('Shape', 'circle')), [
        ':invalidType',
      ]);
    });

    test('When a variant field is invalid then the issue points into it', () {
      final result = validators.validateJson('Shape', {
        'kind': 'circle',
        'radius': -1,
      });

      expect(issuesOf(result), ['radius:tooSmall']);
    });

    test('When a variant refers to a luthor DTO then its own rules run', () {
      final result = validators.validateJson('Shape', {
        'kind': 'square',
        'side': 3,
        'tag': {'label': 'forbidden'},
      });

      expect(issuesOf(result), ['tag.label:custom']);
    });
  });

  group('Given a generic DTO instance whose items are a union', () {
    test('When every item is a valid variant then it passes', () {
      final result = validators.validateJson('CursorPageShape', {
        'items': [
          {'kind': 'circle', 'radius': 1},
          {'kind': 'square', 'side': 2, 'tag': null},
        ],
        'nextCursor': null,
      });

      expect(result, isA<ValidationSuccess<Object?>>());
    });

    test('When an item matches no variant then it fails at that item', () {
      final result = validators.validateJson('CursorPageShape', {
        'items': [
          {'kind': 'circle', 'radius': 1},
          {'kind': 'square', 'side': 'two'},
        ],
      });

      expect(issuesOf(result), ['items.1:invalidUnion']);
    });

    test('When the list is longer than its maximum then it fails', () {
      final result = validators.validateJson('CursorPageShape', {
        'items': [
          for (var side = 0; side < 3; side++) {'kind': 'square', 'side': side},
        ],
      });

      final failure = result as ValidationFailure;
      expect(issuesOf(result), ['items:custom']);
      expect(failure.issues.single.message, 'items must have at most 2 items');
    });
  });

  group('Given an object DTO with every field type', () {
    test('When every field is valid then it passes', () {
      expect(
        validators.validateJson('Profile', _validProfile),
        isA<ValidationSuccess<Object?>>(),
      );
    });

    test('When fields break their constraints then each is reported', () {
      final result = validators.validateJson('Profile', {
        'email': 'not-an-email',
        'handle': 'TOOLONG',
        'role': 'owner',
        'scores': {'a': 'one'},
        'aliases': <Object?>[],
        'active': 'yes',
      });

      expect(issuesOf(result), [
        'email:invalidEmail',
        'handle:tooLong',
        'handle:invalidPattern',
        'role:notOneOf',
        'scores.a:invalidType',
        'aliases:custom',
        'active:invalidType',
      ]);
    });

    test('When a required field is missing then it is required', () {
      final result = validators.validateJson(
        'Profile',
        {..._validProfile}..remove('email'),
      );

      expect(issuesOf(result), ['email:required']);
    });

    test('When a strict DTO gets an unknown key then it is rejected', () {
      final result = validators.validateJson('Profile', {
        ..._validProfile,
        'admin': true,
      });

      expect(issuesOf(result), ['admin:unrecognizedKey']);
    });
  });

  group('Given a string field with text rules', () {
    bool accepts(DtoFieldConstraints constraints, String value) {
      final result = LuthorDtoValidators(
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
      ).validateJson('A', {'a': value});
      return result is ValidationSuccess;
    }

    for (final (name, constraints, valid, invalid) in const [
      (
        'url',
        DtoFieldConstraints(format: DtoStringFormat.url),
        'https://a.dev',
        'mailto:a@b.dev',
      ),
      (
        'url schemes',
        DtoFieldConstraints(
          format: DtoStringFormat.url,
          allowedSchemes: ['https'],
        ),
        'https://a.dev',
        'http://a.dev',
      ),
      (
        'uri schemes',
        DtoFieldConstraints(
          format: DtoStringFormat.uri,
          allowedSchemes: ['mailto'],
        ),
        'mailto:a@b.dev',
        'https://a.dev',
      ),
      ('ip', DtoFieldConstraints(format: DtoStringFormat.ip), '::1', '1.2.3'),
      (
        'ipv4',
        DtoFieldConstraints(format: DtoStringFormat.ipv4),
        '127.0.0.1',
        '::1',
      ),
      (
        'ipv6',
        DtoFieldConstraints(format: DtoStringFormat.ipv6),
        '::1',
        '127.0.0.1',
      ),
      (
        'cuid',
        DtoFieldConstraints(format: DtoStringFormat.cuid),
        'cjld2cjxh0000qzrmn831i7rn',
        'x-1',
      ),
      (
        'cuid2',
        DtoFieldConstraints(format: DtoStringFormat.cuid2),
        'tz4a98xxat96iws9zmbrgj3a',
        'A1',
      ),
      ('emoji', DtoFieldConstraints(format: DtoStringFormat.emoji), '🎉', 'a'),
      ('prefix', DtoFieldConstraints(startsWith: 'a.'), 'a.b', 'ab'),
      ('suffix', DtoFieldConstraints(endsWith: 'z'), 'az', 'za'),
      ('contained text', DtoFieldConstraints(contains: 'm'), 'ama', 'aa'),
    ]) {
      test('When the rule is $name Then it is enforced', () {
        expect(accepts(constraints, valid), isTrue);
        expect(accepts(constraints, invalid), isFalse);
      });
    }

    test('When the rule is a file Then no JSON string passes', () {
      expect(
        accepts(
          const DtoFieldConstraints(format: DtoStringFormat.binary),
          'bytes',
        ),
        isFalse,
      );
    });
  });

  group('Given a component without metadata', () {
    test('When it is validated then it fails loudly', () {
      expect(
        () => validators.validateJson('MissingDto', const {}),
        throwsArgumentError,
      );
    });

    test('When a luthor schema is given then it is used as is', () {
      expect(
        issuesOf(validators.validateJson('TagDto', {'label': 'forbidden'})),
        ['label:custom'],
      );
    });
  });
}
