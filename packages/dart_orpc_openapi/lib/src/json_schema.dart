import 'package:dart_orpc_core/dart_orpc_core.dart';

/// The shape of the schemas a [JsonSchemaGenerator] writes.
enum JsonSchemaStyle {
  /// OpenAPI 3.0 Schema Objects, as `createOpenApiDocument` writes them.
  ///
  /// Nested DTOs are `{"$ref": "#/components/schemas/<Name>"}`, and nullable
  /// values carry `nullable: true`. Read them inside an OpenAPI document,
  /// whose `components.schemas` holds every DTO.
  openApiComponent,

  /// Self-contained JSON Schema (draft 2020-12).
  ///
  /// The root DTO is written in place; every DTO it reaches is a
  /// `{"$ref": "#/$defs/<Name>"}` defined once under the root's `$defs`, so
  /// recursive DTOs work. Nullable values accept `null` through the `type`
  /// keyword or `anyOf`. Suits consumers that resolve local references, such
  /// as an MCP tool's `inputSchema`.
  selfContained,

  /// JSON Schema (draft 2020-12) without any `$ref`: every nested DTO is
  /// written in place.
  ///
  /// Suits consumers that do not resolve references, such as Gemini function
  /// declarations (`parametersJsonSchema`). A recursive DTO cannot be written
  /// this way; asking for one throws an [ArgumentError].
  inline,
}

/// Writes JSON Schemas for the DTOs in [schemas] and for the type codes in
/// procedure metadata.
///
/// The schemas come from the same build-time metadata as OpenAPI and input
/// validation, so a tool declaration built from them describes exactly what
/// the procedure accepts:
///
/// ```dart
/// final generator = JsonSchemaGenerator(const AppModule().dtoSchemaRegistry());
/// final metadata = const AppModule().procedureMetadata()['order.create']!;
/// final parameters = generator.procedureInput(metadata);
/// ```
///
/// Properties are sorted by wire name and `$defs` by DTO name, so the output
/// is deterministic. Field constraints map to the matching JSON Schema
/// keywords (`minLength`, `maximum`, `pattern`, `format`, ...), and strict
/// DTOs forbid unknown properties with `additionalProperties: false`.
///
/// A type code that names neither a JSON type nor a DTO in [schemas], such
/// as a DTO without `@luthor`, is written as `{"type": "object"}`. Pass
/// [strict] to throw instead, so a missing DTO fails loudly rather than
/// leaving a tool or document without its parameters.
final class JsonSchemaGenerator {
  const JsonSchemaGenerator(
    this.schemas, {
    this.style = JsonSchemaStyle.selfContained,
    this.strict = false,
  });

  final DtoSchemaRegistry schemas;
  final JsonSchemaStyle style;

  /// Whether a type code or DTO reference missing from [schemas] throws an
  /// [ArgumentError] instead of being written as an open object, or, for a
  /// DTO field in [JsonSchemaStyle.openApiComponent], as a reference to a
  /// component that is not in the document.
  final bool strict;

  /// The schema of the DTO named [name]: an object schema, or a `oneOf` of
  /// its variants for a union DTO.
  ///
  /// Throws an [ArgumentError] when [schemas] has no such DTO, or when
  /// [style] is [JsonSchemaStyle.inline] and the DTO is recursive.
  JsonObject dto(String name) {
    final schema = schemas[name];
    if (schema == null) {
      throw ArgumentError.value(name, 'name', 'No DTO schema with this name');
    }
    final writer = _SchemaWriter(this);
    return writer.finish(writer.object(schema));
  }

  /// The schema of [typeCode], a type as procedure metadata spells it: a
  /// DTO name or generic DTO instance such as `CursorPage<TodoDto>`,
  /// `String`, `int`, `double`, `num`, `bool`, `JsonObject`, `List<T>`,
  /// `Map<String, T>`, `Object` or `Null`, with `?` for nullable.
  ///
  /// Outside [JsonSchemaStyle.openApiComponent], a DTO at the root is written
  /// in place rather than referenced. A type code that is none of these is
  /// written as `{"type": "object"}`, or throws an [ArgumentError] when
  /// [strict] is set.
  JsonObject type(String typeCode) {
    final writer = _SchemaWriter(this);
    return writer.finish(writer.typeCode(typeCode, root: true));
  }

  /// The schema of the value of a REST path, query or header [parameter]:
  /// its [ProcedureParameterMetadata.valueType] and format when it has one,
  /// such as an enum or a repeated query parameter, or else its type code,
  /// with the DTO field's constraints and default.
  ///
  /// The schema is not nullable: whether the parameter may be absent is the
  /// parameter's `required`, not its schema.
  JsonObject parameter(ProcedureParameterMetadata parameter) {
    final writer = _SchemaWriter(this);
    var typeCode = parameter.typeCode.trim();
    if (typeCode.endsWith('?')) {
      typeCode = typeCode.substring(0, typeCode.length - 1);
    }
    final valueType = parameter.valueType ?? _scalarType(typeCode);
    return writer.finish({
      if (valueType == null)
        ...writer.typeCode(typeCode, root: true)
      else ...{
        ...writer.parameterValue(valueType, parameter.format),
        ..._constraints(valueType, parameter.constraints, style),
      },
      'default': ?parameter.defaultValue,
    });
  }

  /// The schema of [procedure]'s input, or `null` when it takes none.
  ///
  /// Tool APIs that need parameters even for a procedure without input
  /// usually take an empty object schema in that case.
  JsonObject? procedureInput(ProcedureMetadata procedure) =>
      switch (procedure.inputTypeCode) {
        final typeCode? => type(typeCode),
        null => null,
      };

  /// The schema of [procedure]'s output, or of each event of a server
  /// stream; `null` when it returns `void`.
  JsonObject? procedureOutput(ProcedureMetadata procedure) =>
      procedure.outputTypeCode == 'void'
      ? null
      : type(procedure.outputTypeCode);
}

/// One schema being written: the DTOs it references, for `$defs`, and the
/// DTOs being expanded, to detect recursion when inlining.
final class _SchemaWriter {
  _SchemaWriter(this._generator);

  final JsonSchemaGenerator _generator;
  final _referenced = <String>{};
  final _expanding = <String>[];

  JsonSchemaStyle get _style => _generator.style;

  JsonObject finish(JsonObject root) {
    if (_style != JsonSchemaStyle.selfContained || _referenced.isEmpty) {
      return root;
    }
    final definitions = <String, JsonObject>{};
    // Each definition can reference further DTOs; expand until none are new.
    while (_referenced.length > definitions.length) {
      for (final name in _referenced.toList()) {
        if (definitions.containsKey(name)) continue;
        definitions[name] = object(_generator.schemas[name]!);
      }
    }
    final sortedNames = definitions.keys.toList()..sort();
    return {
      ...root,
      r'$defs': {for (final name in sortedNames) name: definitions[name]},
    };
  }

  JsonObject object(DtoSchemaMetadata schema) {
    if (_expanding.contains(schema.name)) {
      throw ArgumentError(
        'DTO "${schema.name}" refers to itself through '
        '${[..._expanding.skipWhile((name) => name != schema.name), schema.name].join(' -> ')}, '
        'so it cannot be written inline. Use JsonSchemaStyle.selfContained.',
      );
    }
    _expanding.add(schema.name);
    try {
      if (schema.union case final union?) return _union(union);
      final fields = schema.fields.toList(growable: false)
        ..sort((left, right) => left.wireName.compareTo(right.wireName));
      final required = [
        for (final field in fields)
          if (field.required) field.wireName,
      ];
      return {
        'type': 'object',
        'properties': {
          for (final field in fields) field.wireName: _field(field),
        },
        if (required.isNotEmpty) 'required': required,
        // Strip and passthrough both accept unknown keys, so only strict
        // narrows the documented shape.
        if (schema.unknownKeys == DtoUnknownKeys.strict)
          'additionalProperties': false,
      };
    } finally {
      _expanding.removeLast();
    }
  }

  /// A `oneOf` of [union]'s variants. OpenAPI also gets a `discriminator`
  /// mapping each value to its variant; JSON Schema has no such keyword,
  /// and each variant already requires its own discriminator value.
  JsonObject _union(DtoUnionMetadata union) => {
    'oneOf': [
      for (final variant in union.variants)
        _fieldType(DtoObjectType(variant.component)),
    ],
    if (_style == JsonSchemaStyle.openApiComponent)
      'discriminator': {
        'propertyName': union.discriminator,
        'mapping': {
          for (final variant in union.variants)
            variant.value: '#/components/schemas/${variant.component}',
        },
      },
  };

  JsonObject typeCode(String typeCode, {bool root = false}) {
    final code = typeCode.trim();
    if (code.endsWith('?')) {
      return _nullable(
        this.typeCode(code.substring(0, code.length - 1), root: root),
      );
    }
    if (_generator.schemas.forTypeCode(code) case final schema?) {
      return root && _style != JsonSchemaStyle.openApiComponent
          ? object(schema)
          : _dtoReference(schema);
    }
    if (_typeArguments(code, 'List') case [final element]) {
      return {'type': 'array', 'items': this.typeCode(element)};
    }
    if (_typeArguments(code, 'Map') case [_, final value]) {
      final values = this.typeCode(value);
      return {
        'type': 'object',
        if (values.isNotEmpty) 'additionalProperties': values,
      };
    }
    return switch (code) {
      'String' => {'type': 'string'},
      'int' => _integer,
      'double' || 'num' => {'type': 'number'},
      'bool' => {'type': 'boolean'},
      'JsonObject' => {'type': 'object'},
      'Object' || 'dynamic' => <String, Object?>{},
      // OpenAPI 3.0 has no null type; a nullable schema without a type is
      // the closest it gets.
      'Null' when _style == JsonSchemaStyle.openApiComponent => {
        'nullable': true,
      },
      'Null' => {'type': 'null'},
      _ when _generator.strict => throw ArgumentError.value(
        code,
        'typeCode',
        'Not a JSON type or a DTO in the schema registry, so it has no '
            'schema. Is the DTO missing @luthor?',
      ),
      _ => {'type': 'object'},
    };
  }

  /// [type] with [format] on the value, or on each element of a list.
  JsonObject parameterValue(DtoFieldType type, DtoStringFormat? format) {
    if (format == null) return _fieldType(type);
    final formatted = _constraints(
      const DtoStringType(),
      DtoFieldConstraints(format: format),
      _style,
    );
    return switch (type) {
      DtoListType(:final element) => {
        'type': 'array',
        'items': {..._fieldType(element), ...formatted},
      },
      _ => {..._fieldType(type), ...formatted},
    };
  }

  JsonObject _field(DtoFieldMetadata field) {
    final schema = {
      ..._fieldType(field.type),
      ..._constraints(field.type, field.constraints, _style),
      'default': ?field.defaultValue,
    };
    // Extension keywords are OpenAPI's; strict JSON Schema consumers, such
    // as LLM tool APIs, reject unknown keywords.
    if (field.customValidation && _style == JsonSchemaStyle.openApiComponent) {
      schema['x-dart-orpc-custom-validation'] = true;
    }
    return field.nullable ? _nullable(schema) : schema;
  }

  /// A Dart `int`. OpenAPI documents it as `int64`, the range of a native
  /// `int`; JSON Schema has no such format, so the other styles leave it out.
  /// A browser-safe client on the web holds an `int` in a JavaScript number,
  /// which is exact only up to 2^53.
  JsonObject get _integer => _style == JsonSchemaStyle.openApiComponent
      ? {'type': 'integer', 'format': 'int64'}
      : {'type': 'integer'};

  JsonObject _fieldType(DtoFieldType type) => switch (type) {
    DtoStringType() => {'type': 'string'},
    DtoIntegerType() => _integer,
    DtoNumberType() => {'type': 'number'},
    DtoBooleanType() => {'type': 'boolean'},
    DtoAnyType() => <String, Object?>{},
    DtoFileType() => {'type': 'string', 'format': 'binary'},
    DtoObjectType(:final component) => switch (_generator.schemas[component]) {
      final schema? => _dtoReference(schema),
      // Unknown components keep their name, as OpenAPI always did.
      null
          when _style == JsonSchemaStyle.openApiComponent &&
              !_generator.strict =>
        _componentRef(component),
      null => throw ArgumentError(
        'DTO "$component" is referenced but not in the schema registry.',
      ),
    },
    DtoListType(:final element, :final elementNullable) => {
      'type': 'array',
      'items': _optionallyNullable(_fieldType(element), elementNullable),
    },
    DtoMapType(:final value, :final valueNullable) => {
      'type': 'object',
      'additionalProperties': _optionallyNullable(
        _fieldType(value),
        valueNullable,
      ),
    },
    DtoEnumType(:final values) => {
      if (_enumType(values) case final type?) 'type': type,
      'enum': values,
    },
  };

  JsonObject _dtoReference(DtoSchemaMetadata schema) => switch (_style) {
    JsonSchemaStyle.openApiComponent => _componentRef(schema.name),
    JsonSchemaStyle.selfContained => () {
      _referenced.add(schema.name);
      return <String, Object?>{r'$ref': '#/\$defs/${schema.name}'};
    }(),
    JsonSchemaStyle.inline => object(schema),
  };

  JsonObject _optionallyNullable(JsonObject schema, bool nullable) =>
      nullable ? _nullable(schema) : schema;

  /// [schema], also accepting `null`.
  JsonObject _nullable(JsonObject schema) {
    // An empty schema already accepts null.
    if (schema.isEmpty) return schema;
    if (_style == JsonSchemaStyle.openApiComponent) {
      return {
        // OpenAPI 3.0 ignores keywords next to `$ref`, so wrap it.
        if (schema.containsKey(r'$ref')) 'allOf': [schema] else ...schema,
        // `nullable` does not add null to the values of an `enum`.
        if (schema['enum'] case final List<Object?> values)
          'enum': [...values, if (!values.contains(null)) null],
        'nullable': true,
      };
    }
    final type = schema['type'];
    if (type is String && !schema.containsKey('enum')) {
      return {
        ...schema,
        'type': [type, 'null'],
      };
    }
    return {
      'anyOf': [
        schema,
        {'type': 'null'},
      ],
    };
  }
}

JsonObject _constraints(
  DtoFieldType type,
  DtoFieldConstraints constraints,
  JsonSchemaStyle style,
) {
  final (minKey, maxKey) = switch (type) {
    DtoStringType() => ('minLength', 'maxLength'),
    DtoListType() => ('minItems', 'maxItems'),
    DtoIntegerType() || DtoNumberType() => ('minimum', 'maximum'),
    _ => (null, null),
  };
  final schema = <String, Object?>{};
  if (minKey != null && maxKey != null) {
    if (constraints.min case final min?) schema[minKey] = min;
    if (constraints.max case final max?) schema[maxKey] = max;
    if (constraints.length case final length?
        when type is DtoStringType || type is DtoListType) {
      schema[minKey] = length;
      schema[maxKey] = length;
    }
  }
  if (constraints.format case final format?) {
    schema.addAll(_format(format, style));
  }
  final patterns = [
    ?constraints.pattern,
    if (constraints.startsWith case final text?) '^${RegExp.escape(text)}',
    if (constraints.endsWith case final text?) '${RegExp.escape(text)}\$',
    if (constraints.contains case final text?) RegExp.escape(text),
    if (constraints.allowedSchemes case final schemes when schemes.isNotEmpty)
      '^(?:${schemes.map(_caseInsensitivePattern).join('|')}):',
    switch (constraints.format) {
      DtoStringFormat.cuid => r'^[cC][^\s-]{8,}$',
      DtoStringFormat.cuid2 => r'^[a-z][a-z0-9]*$',
      _ => null,
    },
  ].nonNulls.toList();
  // A schema holds one `pattern`; `allOf` adds the others.
  if (patterns.isNotEmpty) schema['pattern'] = patterns.first;
  if (patterns.length > 1) {
    schema['allOf'] = [
      for (final pattern in patterns.skip(1)) {'pattern': pattern},
    ];
  }
  return schema;
}

JsonObject _format(DtoStringFormat format, JsonSchemaStyle style) =>
    switch (format) {
      DtoStringFormat.email => {'format': 'email'},
      DtoStringFormat.dateTime => {'format': 'date-time'},
      DtoStringFormat.uri || DtoStringFormat.url => {'format': 'uri'},
      DtoStringFormat.uuid => {'format': 'uuid'},
      DtoStringFormat.ipv4 => {'format': 'ipv4'},
      DtoStringFormat.ipv6 => {'format': 'ipv6'},
      DtoStringFormat.ip => {
        'anyOf': [
          {'format': 'ipv4'},
          {'format': 'ipv6'},
        ],
      },
      DtoStringFormat.binary => {'format': 'binary'},
      // Not a registered format. OpenAPI readers show one they do not know;
      // strict JSON Schema consumers, such as LLM tool APIs, reject it.
      DtoStringFormat.emoji when style == JsonSchemaStyle.openApiComponent => {
        'format': 'emoji',
      },
      DtoStringFormat.emoji ||
      DtoStringFormat.cuid ||
      DtoStringFormat.cuid2 => const {},
    };

/// A regular expression for [text] in any case: JSON Schema patterns have no
/// flag for it.
String _caseInsensitivePattern(String text) => [
  for (final character in text.split(''))
    if (character.toLowerCase() != character.toUpperCase())
      '[${character.toLowerCase()}${character.toUpperCase()}]'
    else
      RegExp.escape(character),
].join();

/// The field type of a scalar type code, or `null` for any other.
DtoFieldType? _scalarType(String typeCode) => switch (typeCode) {
  'String' => const DtoStringType(),
  'int' => const DtoIntegerType(),
  'double' || 'num' => const DtoNumberType(),
  'bool' => const DtoBooleanType(),
  _ => null,
};

/// The JSON type shared by every enum value, if there is one.
String? _enumType(List<Object> values) {
  if (values.every((value) => value is String)) return 'string';
  if (values.every((value) => value is int)) return 'integer';
  if (values.every((value) => value is num)) return 'number';
  if (values.every((value) => value is bool)) return 'boolean';
  return null;
}

JsonObject _componentRef(String name) => {
  r'$ref': '#/components/schemas/$name',
};

/// The type arguments of [typeCode] when it is the generic type [name], such
/// as `['String', 'List<int>']` for `Map<String, List<int>>`, else `null`.
List<String>? _typeArguments(String typeCode, String name) {
  if (!typeCode.startsWith('$name<') || !typeCode.endsWith('>')) return null;
  final inner = typeCode.substring(name.length + 1, typeCode.length - 1);
  final arguments = <String>[];
  var depth = 0;
  var start = 0;
  for (var index = 0; index < inner.length; index++) {
    switch (inner[index]) {
      case '<':
        depth++;
      case '>':
        depth--;
      case ',' when depth == 0:
        arguments.add(inner.substring(start, index).trim());
        start = index + 1;
    }
  }
  arguments.add(inner.substring(start).trim());
  return arguments;
}
