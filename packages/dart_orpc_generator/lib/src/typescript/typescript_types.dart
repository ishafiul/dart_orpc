import 'dart:convert';

import 'package:dart_orpc_core/dart_orpc_core.dart';

/// Emits the TypeScript types of DTO schemas.
///
/// Types come from [DtoSchemaMetadata], the model OpenAPI and input
/// validation use, so a field is optional or nullable in TypeScript exactly
/// when the server treats it so.
final class TypeScriptTypes {
  /// [schemas] are the DTOs that may be referenced; [reservedNames] are type
  /// names the rest of the file declares, which no DTO may take.
  TypeScriptTypes(
    Iterable<DtoSchemaMetadata> schemas, {
    required Set<String> reservedNames,
  }) : _schemas = {for (final schema in schemas) schema.name: schema},
       _reserved = {..._globalNames, ...reservedNames} {
    for (final schema in _schemas.values) {
      final union = schema.union;
      if (union == null) continue;
      for (final variant in union.variants) {
        _discriminators
            .putIfAbsent(variant.component, () => {})
            .putIfAbsent(union.discriminator, () => {})
            .add(variant.value);
      }
    }
  }

  final Map<String, DtoSchemaMetadata> _schemas;
  final Set<String> _reserved;

  /// Discriminator keys and their values, by variant component.
  final Map<String, Map<String, Set<String>>> _discriminators = {};
  final Map<String, String> _declarations = {};

  /// The name of the DTO [component], whose declaration is then part of
  /// [declarations]. A name the file already uses gets a trailing `_`.
  String reference(String component) {
    var name = component;
    while (_reserved.contains(name) ||
        name != component && _schemas.containsKey(name)) {
      name = '${name}_';
    }
    if (!_declarations.containsKey(component)) {
      // Entered first, so a DTO that refers to itself ends the walk.
      _declarations[component] = '';
      _declarations[component] = _declare(component, name);
    }
    return name;
  }

  /// The declarations of every referenced DTO and those they use, sorted.
  Iterable<String> get declarations => [
    for (final component in _declarations.keys.toList()..sort())
      _declarations[component]!,
  ];

  String _declare(String component, String name) {
    final schema = _schemas[component];
    if (schema == null) {
      return '/** `$component` has no `@luthor` schema, so its fields are not '
          'known. */\n'
          'export type $name = { [key: string]: unknown };\n';
    }
    if (schema.union case final union?) {
      final variants = [
        for (final variant in union.variants) reference(variant.component),
      ];
      return 'export type $name = ${variants.toSet().join(' | ')};\n';
    }
    final buffer = StringBuffer()..writeln('export interface $name {');
    for (final field in schema.fields) {
      final values = _discriminators[component]?[field.wireName];
      final type = values == null
          ? of(field.type)
          : values.map(jsonEncode).join(' | ');
      buffer
        ..write(typeScriptDoc(_fieldTags(field), indent: '  '))
        ..writeln(
          '  ${typeScriptProperty(field.wireName)}'
          '${field.required ? '' : '?'}: '
          '$type${field.nullable ? ' | null' : ''};',
        );
    }
    buffer.writeln('}');
    return buffer.toString();
  }

  /// The TypeScript type of [type].
  String of(DtoFieldType type) => switch (type) {
    DtoStringType() => 'string',
    DtoIntegerType() || DtoNumberType() => 'number',
    DtoBooleanType() => 'boolean',
    DtoFileType() => 'Blob',
    DtoAnyType() => 'unknown',
    DtoObjectType(:final component) => reference(component),
    DtoListType(:final element, :final elementNullable) =>
      'Array<${of(element)}${elementNullable ? ' | null' : ''}>',
    DtoMapType(:final value, :final valueNullable) =>
      'Record<string, ${of(value)}${valueNullable ? ' | null' : ''}>',
    DtoEnumType(:final values) =>
      values.isEmpty ? 'never' : values.map(jsonEncode).join(' | '),
  };
}

/// Global types the generated file relies on.
const _globalNames = {
  'AbortSignal',
  'Array',
  'AsyncGenerator',
  'Blob',
  'Error',
  'File',
  'FormData',
  'Headers',
  'JSON',
  'Map',
  'Promise',
  'Record',
  'RequestCredentials',
  'Response',
  'TextDecoder',
};

/// [name] as an object key or class member, quoted when it is not a plain
/// identifier.
String typeScriptProperty(String name) =>
    RegExp(r'^[A-Za-z_$][A-Za-z0-9_$]*$').hasMatch(name)
    ? name
    : jsonEncode(name);

/// A JSDoc comment of [lines], or nothing when there are none.
String typeScriptDoc(List<String> lines, {String indent = ''}) {
  if (lines.isEmpty) return '';
  final safe = [
    for (final line in lines)
      ...line.trimRight().split('\n').map((l) => l.replaceAll('*/', r'*\/')),
  ];
  if (safe case [final only]) return '$indent/** $only */\n';
  return [
    '$indent/**',
    for (final line in safe) '$indent * $line'.trimRight(),
    '$indent */\n',
  ].join('\n');
}

/// The constraints of [field] as JSDoc tags. TypeScript cannot express them;
/// the server checks them.
List<String> _fieldTags(DtoFieldMetadata field) {
  final DtoFieldConstraints(
    :min,
    :max,
    :length,
    :pattern,
    :format,
    :startsWith,
    :endsWith,
    :contains,
    :allowedSchemes,
  ) = field.constraints;
  final (minimum, maximum) = switch (field.type) {
    DtoStringType() => ('minLength', 'maxLength'),
    DtoListType() => ('minItems', 'maxItems'),
    _ => ('minimum', 'maximum'),
  };
  return [
    if (format != null)
      '@format ${format == DtoStringFormat.dateTime ? 'date-time' : format.name}',
    if (length ?? min case final value?) '@$minimum $value',
    if (length ?? max case final value?) '@$maximum $value',
    if (pattern != null) '@pattern $pattern',
    if (startsWith != null) '@startsWith $startsWith',
    if (endsWith != null) '@endsWith $endsWith',
    if (contains != null) '@contains $contains',
    if (allowedSchemes.isNotEmpty)
      '@allowedSchemes ${allowedSchemes.join(', ')}',
    if (field.defaultValue case final value?) '@default ${jsonEncode(value)}',
  ];
}
