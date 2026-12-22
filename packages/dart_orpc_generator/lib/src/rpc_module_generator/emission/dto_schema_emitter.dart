part of '../../rpc_module_generator.dart';

void _writeDtoSchemaSections(
  StringBuffer buffer,
  _ModuleGenerationPlan context,
  List<DtoSchemaMetadata> dtoSchemas,
) {
  final names = context.generatedNames;
  buffer
    ..writeln()
    ..writeln(
      'DtoSchemaRegistry ${names.createLocalDtoSchemaRegistryName}() {',
    );
  if (dtoSchemas.isEmpty) {
    buffer.writeln('  return DtoSchemaRegistry(const []);');
  } else {
    buffer.writeln('  return DtoSchemaRegistry(const [');
    for (final schema in dtoSchemas) {
      buffer.writeln('${_dtoSchemaLiteral(schema)},');
    }
    buffer.writeln('  ]);');
  }
  buffer
    ..writeln('}')
    ..writeln()
    ..writeln(
      'DtoSchemaRegistry ${_publicLocalDtoSchemaRegistryFactoryNameFor(context.moduleName)}() => ${names.createLocalDtoSchemaRegistryName}();',
    )
    ..writeln()
    ..writeln('DtoSchemaRegistry ${names.createDtoSchemaRegistryName}() {')
    ..writeln('  return DtoSchemaRegistry([');
  // Each module contributes only its own DTOs, once, however many paths
  // import it. Composing imported modules' full registries would repeat a
  // shared module's DTOs once per path.
  for (final importedModule in context.rootModule.allImportedModules) {
    buffer.writeln(
      '    ...${_publicLocalDtoSchemaRegistryFactoryNameFor(importedModule.displayName)}().schemas,',
    );
  }
  buffer
    ..writeln('    ...${names.createLocalDtoSchemaRegistryName}().schemas,')
    ..writeln('  ]);')
    ..writeln('}')
    ..writeln()
    ..writeln(
      'DtoSchemaRegistry ${names.composeDtoSchemaRegistryName}() => ${names.createDtoSchemaRegistryName}();',
    );
}

String _dtoSchemaLiteral(DtoSchemaMetadata schema) {
  if (schema.union case final union?) return _dtoUnionLiteral(schema, union);
  final buffer = StringBuffer()
    ..writeln('    DtoSchemaMetadata(')
    ..writeln("      name: '${_escapeDartString(schema.name)}',");
  if (schema.typeCode case final typeCode?) {
    buffer.writeln("      typeCode: '${_escapeDartString(typeCode)}',");
  }
  if (schema.fields.isEmpty) {
    buffer.writeln('      fields: [],');
  } else {
    buffer.writeln('      fields: [');
    for (final field in schema.fields) {
      buffer.writeln('        ${_dtoFieldLiteral(field)},');
    }
    buffer.writeln('      ],');
  }
  if (schema.unknownKeys != DtoUnknownKeys.strip) {
    buffer.writeln(
      '      unknownKeys: DtoUnknownKeys.${schema.unknownKeys.name},',
    );
  }
  buffer.write('    )');
  return buffer.toString();
}

String _dtoUnionLiteral(DtoSchemaMetadata schema, DtoUnionMetadata union) {
  final buffer = StringBuffer()
    ..writeln('    DtoSchemaMetadata.union(')
    ..writeln("      name: '${_escapeDartString(schema.name)}',")
    ..writeln('      union: DtoUnionMetadata(')
    ..writeln(
      "        discriminator: '${_escapeDartString(union.discriminator)}',",
    )
    ..writeln('        variants: [');
  for (final variant in union.variants) {
    buffer.writeln(
      "          DtoUnionVariant(value: '${_escapeDartString(variant.value)}', "
      "component: '${_escapeDartString(variant.component)}'),",
    );
  }
  buffer
    ..writeln('        ],')
    ..writeln('      ),')
    ..write('    )');
  return buffer.toString();
}

/// The module's `LuthorDtoValidators`, when its procedures take or return
/// unions or generic DTO instances, which luthor_generator cannot validate.
///
/// They read the composed registry, since procedures of imported modules'
/// controllers are registered here too, and take the luthor schema of each
/// @luthor DTO those types reach so its custom validators still run.
void _writeDtoValidators(StringBuffer buffer, _ModuleGenerationPlan context) {
  final validation = context.metadataDtoValidation;
  if (!validation.used) return;
  final names = context.generatedNames;
  buffer
    ..writeln()
    ..writeln(
      'final LuthorDtoValidators ${names.dtoValidatorsName} = LuthorDtoValidators(',
    )
    ..writeln('  ${names.createDtoSchemaRegistryName}(),');
  if (validation.luthorSchemas.isNotEmpty) {
    buffer.writeln('  schemas: {');
    for (final name in validation.luthorSchemas) {
      buffer.writeln("    '${_escapeDartString(name)}': \$${name}Schema,");
    }
    buffer.writeln('  },');
  }
  buffer.writeln(');');
}

/// Only non-default properties are written, so the output stays readable.
String _dtoFieldLiteral(DtoFieldMetadata field) {
  final arguments = [
    "wireName: '${_escapeDartString(field.wireName)}'",
    'type: ${_dtoTypeLiteral(field.type)}',
    if (field.nullable) 'nullable: true',
    if (!field.required) 'required: false',
    if (!field.constraints.isEmpty)
      'constraints: ${_dtoConstraintsLiteral(field.constraints)}',
    if (field.customValidation) 'customValidation: true',
    if (field.defaultValue case final value?)
      'defaultValue: ${_metadataValueExpression(value)}',
  ];
  return 'DtoFieldMetadata(${arguments.join(', ')})';
}

String _dtoTypeLiteral(DtoFieldType type) => switch (type) {
  DtoStringType() => 'DtoStringType()',
  DtoIntegerType() => 'DtoIntegerType()',
  DtoNumberType() => 'DtoNumberType()',
  DtoBooleanType() => 'DtoBooleanType()',
  DtoAnyType() => 'DtoAnyType()',
  DtoFileType(:final maxBytes, :final contentTypes) => [
    'DtoFileType(',
    [
      if (maxBytes != null) 'maxBytes: $maxBytes',
      if (contentTypes.isNotEmpty)
        'contentTypes: [${contentTypes.map((type) => "'${_escapeDartString(type)}'").join(', ')}]',
    ].join(', '),
    ')',
  ].join(),
  DtoObjectType(:final component) =>
    "DtoObjectType('${_escapeDartString(component)}')",
  DtoListType(:final element, :final elementNullable) =>
    'DtoListType(${_dtoTypeLiteral(element)}'
        '${elementNullable ? ', elementNullable: true' : ''})',
  DtoMapType(:final value, :final valueNullable) =>
    'DtoMapType(${_dtoTypeLiteral(value)}'
        '${valueNullable ? ', valueNullable: true' : ''})',
  DtoEnumType(:final values) =>
    'DtoEnumType([${values.map(_dtoValueLiteral).join(', ')}])',
};

String _dtoConstraintsLiteral(DtoFieldConstraints constraints) {
  final arguments = [
    if (constraints.min case final min?) 'min: $min',
    if (constraints.max case final max?) 'max: $max',
    if (constraints.length case final length?) 'length: $length',
    if (constraints.pattern case final pattern?)
      "pattern: '${_escapeDartString(pattern)}'",
    if (constraints.format case final format?)
      'format: DtoStringFormat.${format.name}',
    if (constraints.startsWith case final text?)
      "startsWith: '${_escapeDartString(text)}'",
    if (constraints.endsWith case final text?)
      "endsWith: '${_escapeDartString(text)}'",
    if (constraints.contains case final text?)
      "contains: '${_escapeDartString(text)}'",
    if (constraints.allowedSchemes case final schemes when schemes.isNotEmpty)
      'allowedSchemes: [${schemes.map((scheme) => "'${_escapeDartString(scheme)}'").join(', ')}]',
  ];
  return 'DtoFieldConstraints(${arguments.join(', ')})';
}

String _dtoValueLiteral(Object value) =>
    value is String ? "'${_escapeDartString(value)}'" : '$value';
