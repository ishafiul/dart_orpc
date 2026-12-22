/// Build-time description of a DTO's JSON shape and constraints.
///
/// The generator extracts these from `@luthor` DTOs; transports and OpenAPI
/// read them without depending on the validation library.
final class DtoSchemaMetadata {
  const DtoSchemaMetadata({
    required this.name,
    required List<DtoFieldMetadata> fields,
    this.unknownKeys = DtoUnknownKeys.strip,
    this.typeCode,
  }) : _fields = fields,
       union = null;

  /// A union of DTOs, one of which a JSON object picks by the value of its
  /// [DtoUnionMetadata.discriminator] key.
  ///
  /// The union has no fields of its own: each variant is a DTO in the same
  /// registry whose fields include the discriminator.
  const DtoSchemaMetadata.union({
    required this.name,
    required DtoUnionMetadata this.union,
    this.typeCode,
  }) : _fields = const [],
       unknownKeys = DtoUnknownKeys.strip;

  /// The component name, unique within a [DtoSchemaRegistry].
  final String name;

  /// The Dart type this schema describes, as procedure metadata spells it,
  /// when that differs from [name]: `CursorPage<TodoDto>` for the generic
  /// DTO instance named `CursorPageTodoDto`.
  final String? typeCode;

  /// How input validation treats keys the DTO does not declare.
  final DtoUnknownKeys unknownKeys;

  /// The variants, when this schema is a union; `null` for an object.
  final DtoUnionMetadata? union;

  final List<DtoFieldMetadata> _fields;

  // Weak keys retain const construction without a permanent global cache.
  static final _snapshots = Expando<List<DtoFieldMetadata>>();

  /// Fields in declaration order, as an immutable snapshot taken on
  /// [prepare] or first use.
  List<DtoFieldMetadata> get fields =>
      _snapshots[this] ??= List.unmodifiable(_fields);

  /// Snapshots [fields] and every nested enum's values, so later changes to
  /// the lists passed to the constructors are not observed.
  void prepare() {
    for (final field in fields) {
      field.type._prepare();
    }
    union?.variants;
  }
}

/// How a union DTO picks its variant: the [discriminator] key of a JSON
/// object holds one variant's [DtoUnionVariant.value].
final class DtoUnionMetadata {
  const DtoUnionMetadata({
    required this.discriminator,
    required List<DtoUnionVariant> variants,
  }) : _variants = variants;

  /// The JSON key that names the variant.
  final String discriminator;

  final List<DtoUnionVariant> _variants;

  static final _snapshots = Expando<List<DtoUnionVariant>>();

  /// The variants in declaration order, as an immutable snapshot taken on
  /// preparation or first use.
  List<DtoUnionVariant> get variants =>
      _snapshots[this] ??= List.unmodifiable(_variants);
}

/// One variant of a union DTO.
final class DtoUnionVariant {
  const DtoUnionVariant({required this.value, required this.component});

  /// The discriminator value that selects this variant.
  final String value;

  /// The [DtoSchemaMetadata.name] of the variant's object schema.
  final String component;
}

/// How a DTO's validation treats JSON keys it does not declare, matching
/// luthor's unknown-key modes.
enum DtoUnknownKeys {
  /// Unknown keys are accepted and dropped.
  strip,

  /// Unknown keys are accepted and kept.
  passthrough,

  /// Unknown keys fail validation.
  strict,
}

/// One JSON property of a DTO.
final class DtoFieldMetadata {
  const DtoFieldMetadata({
    required this.wireName,
    required this.type,
    this.nullable = false,
    this.required = true,
    this.constraints = const DtoFieldConstraints(),
    this.customValidation = false,
    this.defaultValue,
  });

  /// The JSON key, after `@JsonKey(name:)` and field renaming.
  final String wireName;

  final DtoFieldType type;

  /// Whether the value may be `null`.
  final bool nullable;

  /// Whether input must contain the key.
  final bool required;

  final DtoFieldConstraints constraints;

  /// Whether the field has validation rules that can't be described
  /// statically, such as a custom validator.
  final bool customValidation;

  /// The JSON value the DTO takes when input omits the key, from
  /// `@Default`, `JsonKey(defaultValue:)` or a constructor default; `null`
  /// when it has none or the default isn't a JSON literal.
  final Object? defaultValue;
}

/// The JSON type of a DTO field.
sealed class DtoFieldType {
  const DtoFieldType();

  void _prepare() {}
}

final class DtoStringType extends DtoFieldType {
  const DtoStringType();
}

final class DtoIntegerType extends DtoFieldType {
  const DtoIntegerType();
}

final class DtoNumberType extends DtoFieldType {
  const DtoNumberType();
}

final class DtoBooleanType extends DtoFieldType {
  const DtoBooleanType();
}

/// An uploaded file, an `RpcFile`, sent as a multipart part.
///
/// [maxBytes] caps its size and a non-empty [contentTypes] lists the media
/// types it may declare; `image/*` accepts any subtype.
final class DtoFileType extends DtoFieldType {
  const DtoFileType({this.maxBytes, List<String> contentTypes = const []})
    : _contentTypes = contentTypes;

  final int? maxBytes;
  final List<String> _contentTypes;

  static final _snapshots = Expando<List<String>>();

  /// The accepted media types, as an immutable snapshot.
  List<String> get contentTypes =>
      _snapshots[this] ??= List.unmodifiable(_contentTypes);

  /// Whether [contentType], a media type with optional parameters, is one of
  /// [contentTypes]. Every type is accepted when [contentTypes] is empty.
  bool accepts(String contentType) {
    if (contentTypes.isEmpty) return true;
    final type = contentType.split(';').first.trim().toLowerCase();
    return contentTypes.any(
      (accepted) => accepted.endsWith('/*')
          ? type.startsWith(accepted.substring(0, accepted.length - 1))
          : type == accepted,
    );
  }

  @override
  void _prepare() => contentTypes;
}

/// Any JSON value.
final class DtoAnyType extends DtoFieldType {
  const DtoAnyType();
}

/// A nested DTO, referenced by its [DtoSchemaMetadata.name].
final class DtoObjectType extends DtoFieldType {
  const DtoObjectType(this.component);

  final String component;
}

final class DtoListType extends DtoFieldType {
  const DtoListType(this.element, {this.elementNullable = false});

  final DtoFieldType element;
  final bool elementNullable;

  @override
  void _prepare() => element._prepare();
}

/// A JSON object with string keys and values of one type.
final class DtoMapType extends DtoFieldType {
  const DtoMapType(this.value, {this.valueNullable = false});

  final DtoFieldType value;
  final bool valueNullable;

  @override
  void _prepare() => value._prepare();
}

/// A fixed set of serialized values, such as an enum's JSON values.
final class DtoEnumType extends DtoFieldType {
  const DtoEnumType(List<Object> values) : _values = values;

  final List<Object> _values;

  static final _snapshots = Expando<List<Object>>();

  /// The allowed values, as an immutable snapshot taken on preparation or
  /// first use.
  List<Object> get values => _snapshots[this] ??= List.unmodifiable(_values);

  @override
  void _prepare() => values;
}

/// Declarative constraints on a DTO field.
///
/// [min], [max] and [length] apply to string length, list size, or numeric
/// value, depending on the field type.
final class DtoFieldConstraints {
  const DtoFieldConstraints({
    this.min,
    this.max,
    this.length,
    this.pattern,
    this.format,
    this.startsWith,
    this.endsWith,
    this.contains,
    this.allowedSchemes = const [],
  });

  final num? min;
  final num? max;
  final int? length;

  /// A regular expression the string value must match.
  final String? pattern;

  final DtoStringFormat? format;

  /// The text the string value must start with.
  final String? startsWith;

  /// The text the string value must end with.
  final String? endsWith;

  /// The text the string value must contain.
  final String? contains;

  /// The schemes a [DtoStringFormat.uri] or [DtoStringFormat.url] value may
  /// use, compared without case; empty when any is allowed.
  final List<String> allowedSchemes;

  bool get isEmpty =>
      min == null &&
      max == null &&
      length == null &&
      pattern == null &&
      format == null &&
      startsWith == null &&
      endsWith == null &&
      contains == null &&
      allowedSchemes.isEmpty;

  /// These constraints with [format] in place of their own.
  DtoFieldConstraints withFormat(DtoStringFormat? format) =>
      DtoFieldConstraints(
        min: min,
        max: max,
        length: length,
        pattern: pattern,
        format: format,
        startsWith: startsWith,
        endsWith: endsWith,
        contains: contains,
        allowedSchemes: allowedSchemes,
      );
}

enum DtoStringFormat {
  email,
  dateTime,

  /// An absolute URI.
  uri,

  /// An absolute URI with a host.
  url,
  uuid,

  /// An IPv4 or IPv6 address.
  ip,
  ipv4,
  ipv6,
  cuid,
  cuid2,

  /// One or more emoji and nothing else.
  emoji,

  /// File content, from `@IsFile`. JSON cannot carry it: an input with files
  /// uses `RpcFile` fields instead.
  binary,
}

/// DTO schemas indexed by name.
final class DtoSchemaRegistry {
  DtoSchemaRegistry(Iterable<DtoSchemaMetadata> schemas)
    : _schemas = _indexSchemas(schemas);

  final Map<String, DtoSchemaMetadata> _schemas;

  Iterable<String> get names => _schemas.keys;

  Iterable<DtoSchemaMetadata> get schemas => _schemas.values;

  DtoSchemaMetadata? operator [](String name) => _schemas[name];

  /// The schema of the Dart type [typeCode], as procedure metadata spells
  /// it: a schema whose [DtoSchemaMetadata.typeCode] it is, such as
  /// `CursorPage<TodoDto>`, or else the schema named [typeCode].
  DtoSchemaMetadata? forTypeCode(String typeCode) =>
      _byTypeCode[typeCode] ?? _schemas[typeCode];

  /// Whether a value of [schema] can hold an `RpcFile`: a file field, or a
  /// list, map, nested DTO or union variant that holds one.
  ///
  /// Only such inputs are sent as `multipart/form-data`: OpenAPI documents
  /// them that way, and the HTTP adapter accepts multipart bodies for them
  /// alone.
  bool holdsFiles(DtoSchemaMetadata schema) => _holdsFiles(schema, {});

  /// Whether a value of the field type [type] can hold an `RpcFile`, as for
  /// [holdsFiles].
  bool typeHoldsFiles(DtoFieldType type) => _typeHoldsFiles(type, {});

  bool _holdsFiles(DtoSchemaMetadata schema, Set<String> visited) {
    if (!visited.add(schema.name)) return false;
    if (schema.union case final union?) {
      return union.variants.any(
        (variant) => switch (_schemas[variant.component]) {
          final component? => _holdsFiles(component, visited),
          null => false,
        },
      );
    }
    return schema.fields.any((field) => _typeHoldsFiles(field.type, visited));
  }

  bool _typeHoldsFiles(DtoFieldType type, Set<String> visited) =>
      switch (type) {
        DtoFileType() => true,
        DtoListType(:final element) => _typeHoldsFiles(element, visited),
        DtoMapType(:final value) => _typeHoldsFiles(value, visited),
        DtoObjectType(:final component) => switch (_schemas[component]) {
          final schema? => _holdsFiles(schema, visited),
          null => false,
        },
        _ => false,
      };

  late final Map<String, DtoSchemaMetadata> _byTypeCode = {
    for (final schema in _schemas.values)
      if (schema.typeCode case final typeCode?) typeCode: schema,
  };

  static Map<String, DtoSchemaMetadata> _indexSchemas(
    Iterable<DtoSchemaMetadata> schemas,
  ) {
    final indexed = <String, DtoSchemaMetadata>{};
    final typeCodes = <String>{};

    for (final schema in schemas) {
      // Modules that use the same DTO each emit the same const literal,
      // which Dart canonicalizes to one instance, so a composed registry
      // sees it once per module. A different schema under the name is
      // still a conflict.
      if (identical(indexed[schema.name], schema)) continue;
      if (indexed.containsKey(schema.name)) {
        throw StateError('Duplicate DTO schema "${schema.name}".');
      }
      if (schema.typeCode case final typeCode? when !typeCodes.add(typeCode)) {
        throw StateError('Duplicate DTO schema type code "$typeCode".');
      }
      schema.prepare();
      if (schema.union case final union?) _checkUnion(schema.name, union);
      final wireNames = <String>{};
      for (final field in schema.fields) {
        if (!wireNames.add(field.wireName)) {
          throw StateError(
            'Duplicate wire name "${field.wireName}" in DTO schema '
            '"${schema.name}".',
          );
        }
      }

      indexed[schema.name] = schema;
    }

    return Map.unmodifiable(indexed);
  }

  static void _checkUnion(String name, DtoUnionMetadata union) {
    if (union.variants.isEmpty) {
      throw StateError('Union DTO schema "$name" has no variants.');
    }
    final values = <String>{};
    for (final variant in union.variants) {
      if (!values.add(variant.value)) {
        throw StateError(
          'Duplicate discriminator value "${variant.value}" in union DTO '
          'schema "$name".',
        );
      }
    }
  }
}
