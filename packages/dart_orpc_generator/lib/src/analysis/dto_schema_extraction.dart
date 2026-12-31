import 'package:analyzer/dart/constant/value.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/nullability_suffix.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:luthor/luthor.dart';
import 'package:source_gen/source_gen.dart';

import 'dto_field_discovery.dart';

const _luthorChecker = TypeChecker.typeNamed(Luthor, inPackage: 'luthor');

/// The package that owns [element], from its library's `package:` URI.
///
/// Returns `null` for libraries outside `lib/`, such as test fixtures.
String? dtoOwningPackage(Element element) {
  final uri = element.library?.uri;
  if (uri == null || uri.scheme != 'package' || uri.pathSegments.isEmpty) {
    return null;
  }
  return uri.pathSegments.first;
}

/// The schema extracted from one DTO, plus the DTOs its fields reference.
final class DtoSchemaExtraction {
  const DtoSchemaExtraction({
    required this.schema,
    required this.references,
    required this.jsonKeys,
    this.variants = const [],
    this.annotatedUnknownKeys,
  });

  /// The schema, with the annotated unknown-key mode or else the default
  /// given to [extractDtoSchema].
  final DtoSchemaMetadata schema;

  /// The object schema of each variant, in declaration order, when
  /// [schema] is a union; otherwise empty.
  final List<DtoSchemaMetadata> variants;

  /// The mode from `@Luthor(unknownKeys: ...)`, or `null` when the DTO does
  /// not set one and luthor_generator's builder option applies.
  final DtoUnknownKeys? annotatedUnknownKeys;

  /// Each serialized field's JSON key, by Dart parameter name.
  final Map<String, String> jsonKeys;

  /// Referenced DTO types in first-use order, without duplicates: classes,
  /// unions, and generic DTO instances such as `CursorPage<TodoDto>`.
  final List<InterfaceType> references;
}

/// A freezed union: a class whose factory constructors redirect to one
/// generated class per variant, serialized with a discriminator key.
final class DtoUnionDeclaration {
  const DtoUnionDeclaration({
    required this.element,
    required this.discriminator,
    required this.variants,
  });

  final InterfaceElement element;

  /// The JSON key naming the variant: `@Freezed(unionKey:)`, or freezed's
  /// default `runtimeType`.
  final String discriminator;

  final List<DtoUnionVariantDeclaration> variants;
}

/// One variant of a [DtoUnionDeclaration].
final class DtoUnionVariantDeclaration {
  const DtoUnionVariantDeclaration({
    required this.value,
    required this.component,
    required this.constructor,
    this.variantClass,
  });

  /// The discriminator value: `@FreezedUnionValue`, or else the
  /// constructor name after `@Freezed(unionValueCase:)`.
  final String value;

  /// The variant's schema name: the class the factory redirects to, or the
  /// union and constructor names when that class is private.
  final String component;

  /// The factory constructor, whose parameters are the variant's fields.
  final ConstructorElement constructor;

  /// The class the factory redirects to, once freezed has generated it.
  final InterfaceElement? variantClass;
}

/// [element] as a freezed union, or `null` when it declares no variants.
///
/// A class is a union when it has two or more redirecting factory
/// constructors besides `fromJson`. Unions without `@Freezed`, and unions
/// with a `fallbackUnion`, whose JSON cannot be described, fail the build.
DtoUnionDeclaration? readDtoUnion(InterfaceElement element) {
  final constructors = _unionConstructors(element);
  if (constructors.length < 2) return null;
  final name = element.displayName;
  final freezed = _annotation(element, 'freezed_annotation', 'Freezed');
  if (freezed == null) {
    throw InvalidGenerationSourceError(
      'DTO "$name" is a union of factory constructors without @Freezed. '
      'Declare it as a freezed union, whose JSON names the variant, so its '
      'schema can be described.',
      element: element,
    );
  }
  final reader = ConstantReader(freezed);
  final fallback = reader.peek('fallbackUnion');
  if (fallback != null && !fallback.isNull) {
    throw InvalidGenerationSourceError(
      'Union DTO "$name" sets @Freezed(fallbackUnion:), which decodes '
      'unknown variants that its schema cannot describe.',
      element: element,
    );
  }
  final valueCase = _fieldRename(
    freezed,
    field: 'unionValueCase',
    fail: (problem) => throw InvalidGenerationSourceError(
      'Union DTO "$name" uses $problem',
      element: element,
    ),
  );
  final variants = <DtoUnionVariantDeclaration>[];
  final values = <String>{};
  for (final constructor in constructors) {
    final constructorName = switch (constructor.name) {
      null || '' || 'new' => null,
      final named => named,
    };
    final explicit = _annotation(
      constructor,
      'freezed_annotation',
      'FreezedUnionValue',
    );
    final value =
        (explicit == null
            ? null
            : ConstantReader(explicit).peek('value')?.stringValue) ??
        (constructorName == null
            ? 'default'
            : valueCase.apply(constructorName));
    if (!values.add(value)) {
      throw InvalidGenerationSourceError(
        'Union DTO "$name" has two variants with the discriminator value '
        '"$value".',
        element: constructor,
      );
    }
    final redirected = constructor.redirectedConstructor?.enclosingElement;
    final variantClass = redirected is InterfaceElement ? redirected : null;
    final className = variantClass?.displayName;
    variants.add(
      DtoUnionVariantDeclaration(
        value: value,
        component: className != null && !className.startsWith('_')
            ? className
            : '$name${_FieldRename.pascal.apply(constructorName ?? 'default')}',
        constructor: constructor,
        variantClass: variantClass,
      ),
    );
  }
  return DtoUnionDeclaration(
    element: element,
    discriminator: reader.peek('unionKey')?.stringValue ?? 'runtimeType',
    variants: List.unmodifiable(variants),
  );
}

/// Whether [element] declares union variants, as [readDtoUnion] reads
/// them, or implements a class that does, as freezed's variant classes do.
///
/// Unlike [readDtoUnion], it never fails the build.
bool isDtoUnionOrVariant(InterfaceElement element) =>
    _unionConstructors(element).length >= 2 ||
    element.allSupertypes.any(
      (supertype) => _unionConstructors(supertype.element).length >= 2,
    );

List<ConstructorElement> _unionConstructors(InterfaceElement element) => [
  for (final constructor in element.constructors)
    if (constructor.isFactory &&
        constructor.redirectedConstructor != null &&
        constructor.displayName != 'fromJson')
      constructor,
];

/// Whether [element] is a generic DTO whose JSON helpers take a converter
/// per type parameter, as `genericArgumentFactories` writes them:
/// `fromJson(json, fromJsonT)` and `toJson(toJsonT)`.
bool isGenericDtoClass(InterfaceElement element) {
  final count = element.typeParameters.length;
  if (count == 0) return false;
  final fromJson =
      element.getNamedConstructor('fromJson') ??
      element.methods
          .where(
            (method) => method.isStatic && method.displayName == 'fromJson',
          )
          .firstOrNull;
  final toJson = element.lookUpMethod(name: 'toJson', library: element.library);
  return fromJson != null &&
      fromJson.formalParameters.length == count + 1 &&
      fromJson.formalParameters
          .skip(1)
          .every((parameter) => parameter.type is FunctionType) &&
      toJson != null &&
      !toJson.isStatic &&
      toJson.formalParameters.length == count &&
      toJson.formalParameters.every(
        (parameter) => parameter.type is FunctionType,
      );
}

/// Whether [type] is described by metadata that luthor_generator cannot
/// generate a validator for: a freezed union or a generic DTO instance.
bool isMetadataDtoType(DartType type) {
  if (type is! InterfaceType) return false;
  final element = type.element;
  return (type.typeArguments.isNotEmpty && isGenericDtoClass(element)) ||
      (type.typeArguments.isEmpty &&
          (readDtoUnion(element) != null || hasRpcFileFields(element)));
}

/// Whether [type] is `RpcFile` from dart_orpc_core.
bool isRpcFileType(DartType type) =>
    type is InterfaceType &&
    type.element.displayName == 'RpcFile' &&
    type.element.library.uri.toString().startsWith('package:dart_orpc_core/');

/// Whether a constructor parameter of [element] is an `RpcFile`, or a list
/// of them. luthor_generator cannot describe files, so such DTOs are
/// validated from their schema metadata.
bool hasRpcFileFields(InterfaceElement element) =>
    discoverDtoConstructorParameters(element).any(
      (candidate) => switch (candidate.type) {
        InterfaceType(isDartCoreList: true, typeArguments: [final item]) =>
          isRpcFileType(item),
        final type => isRpcFileType(type),
      },
    );

/// The schema name of the DTO type [type]: the class name, followed by the
/// name of each type argument of a generic DTO instance, such as
/// `CursorPageTodoDto` for `CursorPage<TodoDto>`.
String dtoComponentName(InterfaceType type) => [
  type.element.displayName,
  for (final argument in type.typeArguments) _typeArgumentName(argument),
].join();

String _typeArgumentName(DartType type) {
  if (type is! InterfaceType) return type.getDisplayString();
  final name = type.element.displayName;
  if (type.isDartCoreList || type.isDartCoreMap || type.isDartCoreSet) {
    return [
      name,
      for (final argument in type.typeArguments.skip(
        type.isDartCoreMap ? 1 : 0,
      ))
        _typeArgumentName(argument),
    ].join();
  }
  if (type.element.library.isDartCore) return _FieldRename.pascal.apply(name);
  return dtoComponentName(type);
}

/// Describes [dto]'s JSON shape and constraints at build time.
///
/// Fields come from the unnamed constructor's parameters, so plain classes
/// and freezed factories both work. Wire names, exclusions and defaults follow
/// json_serializable; constraints come from luthor annotations on the
/// parameter or its field. Shapes that can't be described fail the build with
/// an [InvalidGenerationSourceError] naming the DTO and field.
///
/// [isDto] decides which class types become references; by default, classes
/// annotated with `@luthor`. [defaultUnknownKeys] applies when the DTO's
/// `@Luthor` annotation sets no `unknownKeys`.
DtoSchemaExtraction extractDtoSchema(
  InterfaceElement dto, {
  bool Function(InterfaceElement element)? isDto,
  DtoUnknownKeys defaultUnknownKeys = DtoUnknownKeys.strip,
}) => extractDtoTypeSchema(
  dto.thisType,
  isDto: isDto,
  defaultUnknownKeys: defaultUnknownKeys,
);

/// Describes the DTO type [type], like [extractDtoSchema]; [type] may also
/// be a generic DTO instance such as `CursorPage<TodoDto>`, whose schema is
/// named by [dtoComponentName] and has the type arguments in place of the
/// type parameters.
DtoSchemaExtraction extractDtoTypeSchema(
  InterfaceType type, {
  bool Function(InterfaceElement element)? isDto,
  DtoUnknownKeys defaultUnknownKeys = DtoUnknownKeys.strip,
}) {
  return _DtoSchemaExtractor(
    type,
    isDto ?? _luthorChecker.hasAnnotationOfExact,
    defaultUnknownKeys,
  ).extract();
}

final class _DtoSchemaExtractor {
  _DtoSchemaExtractor(this.type, this.isDto, this.defaultUnknownKeys)
    : dto = type.element,
      _substitution = {
        for (final (index, parameter) in type.element.typeParameters.indexed)
          parameter: type.typeArguments[index],
      };

  final InterfaceType type;
  final InterfaceElement dto;
  final bool Function(InterfaceElement element) isDto;
  final DtoUnknownKeys defaultUnknownKeys;
  final Map<TypeParameterElement, DartType> _substitution;
  final List<InterfaceType> _references = [];

  /// The class whose fields back the parameters being read: the DTO, or a
  /// union variant's generated class.
  late InterfaceElement _fieldOwner = dto;

  String get _dtoName => dto.displayName;

  DtoSchemaExtraction extract() {
    final union = _checkShape();
    if (union != null) return _extractUnion(union);
    final rename = _classFieldRename([dto, ..._unnamedConstructors]);
    final annotatedUnknownKeys = _annotatedUnknownKeys();
    final fields = <DtoFieldMetadata>[];
    final jsonKeys = <String, String>{};
    for (final candidate in discoverDtoConstructorParameters(dto)) {
      final parameter = candidate.element as FormalParameterElement;
      final field = _field(parameter, rename);
      if (field == null) continue;
      fields.add(field);
      jsonKeys[parameter.displayName] = field.wireName;
    }
    final generic = type.typeArguments.isNotEmpty;
    return DtoSchemaExtraction(
      schema: DtoSchemaMetadata(
        name: generic ? dtoComponentName(type) : _dtoName,
        typeCode: generic ? type.getDisplayString() : null,
        fields: List.unmodifiable(fields),
        unknownKeys: annotatedUnknownKeys ?? defaultUnknownKeys,
      ),
      annotatedUnknownKeys: annotatedUnknownKeys,
      references: List.unmodifiable(_references),
      jsonKeys: Map.unmodifiable(jsonKeys),
    );
  }

  /// The union schema, with one object schema per variant whose fields are
  /// the discriminator, as an enum of the variant's value, and the factory
  /// constructor's parameters.
  DtoSchemaExtraction _extractUnion(DtoUnionDeclaration union) {
    final variants = <DtoSchemaMetadata>[];
    for (final variant in union.variants) {
      _fieldOwner = variant.variantClass ?? dto;
      final rename = _classFieldRename([dto, variant.constructor]);
      final fields = <DtoFieldMetadata>[
        DtoFieldMetadata(
          wireName: union.discriminator,
          type: DtoEnumType([variant.value]),
        ),
      ];
      for (final parameter in variant.constructor.formalParameters) {
        if (parameter.displayName.startsWith('_')) continue;
        final field = _field(parameter, rename);
        if (field == null) continue;
        if (field.wireName == union.discriminator) {
          _fail(
            'Union DTO "$_dtoName" variant "${variant.value}" has a field '
            'serialized as "${union.discriminator}", the discriminator key',
            parameter,
          );
        }
        fields.add(field);
      }
      variants.add(
        DtoSchemaMetadata(
          name: variant.component,
          fields: List.unmodifiable(fields),
          unknownKeys: defaultUnknownKeys,
        ),
      );
    }
    return DtoSchemaExtraction(
      schema: DtoSchemaMetadata.union(
        name: _dtoName,
        union: DtoUnionMetadata(
          discriminator: union.discriminator,
          variants: [
            for (final variant in union.variants)
              DtoUnionVariant(
                value: variant.value,
                component: variant.component,
              ),
          ],
        ),
      ),
      variants: List.unmodifiable(variants),
      references: List.unmodifiable(_references),
      jsonKeys: const {},
    );
  }

  Iterable<ConstructorElement> get _unnamedConstructors =>
      dto.constructors.where(
        (constructor) =>
            (constructor.name ?? '').isEmpty || constructor.name == 'new',
      );

  /// Fails for shapes that can't be described; returns the union when [dto]
  /// is a freezed union.
  DtoUnionDeclaration? _checkShape() {
    if (dto.typeParameters.isNotEmpty) {
      if (!isGenericDtoClass(dto)) {
        _fail(
          'DTO "$_dtoName" is generic without genericArgumentFactories JSON '
          'helpers: fromJson(json, fromJsonT) and toJson(toJsonT)',
          dto,
        );
      }
      if (type.typeArguments.any((argument) => argument is TypeParameterType)) {
        _fail(
          'DTO "$_dtoName" is generic; describe an instance such as '
          '"$_dtoName<TodoDto>" instead',
          dto,
        );
      }
      for (final argument in type.typeArguments) {
        if (_isNullable(argument)) {
          _fail(
            'DTO "${type.getDisplayString()}" has the nullable type argument '
            '"${argument.getDisplayString()}"; make the field that holds it '
            'nullable instead',
            dto,
          );
        }
      }
    }
    final union = readDtoUnion(dto);
    if (union != null) return union;
    if (dto case ClassElement(isSealed: true)) {
      _fail(
        'DTO "$_dtoName" is sealed without freezed union constructors; '
        'declare it as a freezed union so its JSON names the variant',
        dto,
      );
    }
    return null;
  }

  /// Class-level json_serializable settings of [elements]: rejects
  /// converters, then returns the field rename.
  _FieldRename _classFieldRename(List<Element> elements) {
    for (final element in elements) {
      if (_hasJsonConverter(element)) {
        _fail(
          'DTO "$_dtoName" uses a JsonConverter on the class or its '
          'constructor, whose JSON types cannot be described',
          element,
        );
      }
      final serializable = _serializable(element);
      final converters = serializable == null
          ? null
          : ConstantReader(serializable).peek('converters');
      if (converters != null && converters.listValue.isNotEmpty) {
        _fail(
          'DTO "$_dtoName" uses JsonSerializable converters, whose JSON '
          'types cannot be described',
          element,
        );
      }
    }
    for (final element in elements) {
      final serializable = _serializable(element);
      if (serializable != null) return _readFieldRename(serializable, element);
    }
    return _FieldRename.none;
  }

  /// The `unknownKeys` of the DTO's `@Luthor` annotation, if it sets one.
  DtoUnknownKeys? _annotatedUnknownKeys() {
    final luthor = _annotation(dto, 'luthor', 'Luthor');
    final value = luthor == null
        ? null
        : ConstantReader(luthor).peek('unknownKeys');
    if (value == null || value.isNull) return null;
    final name =
        value.objectValue.variable?.displayName ??
        value.objectValue.getField('_name')?.toStringValue();
    return DtoUnknownKeys.values.firstWhere(
      (mode) => mode.name == name,
      orElse: () =>
          _fail('DTO "$_dtoName" uses an unsupported unknownKeys "$name"', dto),
    );
  }

  DartObject? _serializable(Element element) =>
      _annotation(element, 'json_annotation', 'JsonSerializable');

  DtoFieldMetadata? _field(
    FormalParameterElement parameter,
    _FieldRename rename,
  ) {
    final sources = <Element>[parameter, ?_declaredField(parameter)];
    final name = parameter.displayName;

    final jsonKey = _firstAnnotation(sources, 'json_annotation', 'JsonKey');
    final jsonKeyReader = jsonKey == null ? null : ConstantReader(jsonKey);
    if (_isTrue(jsonKeyReader, 'ignore') ||
        _isFalse(jsonKeyReader, 'includeFromJson')) {
      return null;
    }
    if (!(jsonKeyReader?.peek('readValue')?.isNull ?? true)) {
      _fail(
        'DTO "$_dtoName" field "$name" uses JsonKey readValue, which can '
        'read keys the schema does not declare',
        parameter,
      );
    }
    if (_isFalse(jsonKeyReader, 'includeToJson')) {
      return null;
    }

    if (!(jsonKeyReader?.peek('fromJson')?.isNull ?? true) ||
        !(jsonKeyReader?.peek('toJson')?.isNull ?? true)) {
      _fail(
        'DTO "$_dtoName" field "$name" uses JsonKey fromJson/toJson, whose '
        'JSON type cannot be described',
        parameter,
      );
    }
    if (sources.any(_hasJsonConverter)) {
      _fail(
        'DTO "$_dtoName" field "$name" uses a JsonConverter, whose JSON type '
        'cannot be described',
        parameter,
      );
    }

    final type = switch (parameter.type) {
      TypeParameterType(:final element) =>
        _substitution[element] ?? parameter.type,
      final type => type,
    };
    final nullable = _isNullable(parameter.type) || _isNullable(type);
    final freezedDefault = _firstAnnotation(
      sources,
      'freezed_annotation',
      'Default',
    );
    final jsonKeyDefault = jsonKeyReader?.peek('defaultValue');
    final hasDefault =
        parameter.hasDefaultValue ||
        freezedDefault != null ||
        !(jsonKeyDefault?.isNull ?? true);
    // json_serializable prefers JsonKey's default to the constructor's.
    final defaultValue = switch ((jsonKeyDefault, freezedDefault)) {
      (final ConstantReader reader, _) when !reader.isNull =>
        reader.objectValue,
      (_, final DartObject annotation?) => annotation.getField('defaultValue'),
      _ => parameter.hasDefaultValue ? parameter.computeConstantValue() : null,
    };
    final required =
        _isTrue(jsonKeyReader, 'required') || (!nullable && !hasDefault);

    var constraints = _constraints(sources);
    if (_isDateTime(type) && constraints.format == null) {
      constraints = constraints.withFormat(DtoStringFormat.dateTime);
    }

    // luthor checks an @IsFile field as file content whatever its Dart type.
    final isFile = _firstAnnotation(sources, 'luthor', 'IsFile') != null;
    if (isFile) {
      constraints = const DtoFieldConstraints(format: DtoStringFormat.binary);
    }

    return DtoFieldMetadata(
      wireName: jsonKeyReader?.peek('name')?.stringValue ?? rename.apply(name),
      type: isFile ? const DtoStringType() : _type(type, parameter),
      nullable: nullable,
      required: required,
      constraints: constraints,
      customValidation:
          _firstAnnotation(sources, 'luthor', 'WithCustomValidator') != null ||
          _firstAnnotation(sources, 'luthor', 'WithSchemaCustomValidator') !=
              null,
      defaultValue: defaultValue == null ? null : _jsonDefault(defaultValue),
    );
  }

  /// [value] as a JSON value: a scalar, an enum's JSON value, or a list or
  /// String-keyed map of them. `null` for `null` and for anything else, such
  /// as a const DTO instance, which the schema then leaves undocumented.
  Object? _jsonDefault(DartObject value) {
    if (value.isNull) return null;
    final type = value.type;
    if (type is InterfaceType && type.element is EnumElement) {
      final element = type.element as EnumElement;
      final name = value.variable?.displayName;
      final index = element.constants.indexWhere(
        (constant) => constant.displayName == name,
      );
      if (index < 0) return null;
      try {
        return jsonEnumValues(
          element,
          fail: (problem) => throw ArgumentError(problem),
        )[index];
      } on ArgumentError {
        return null;
      }
    }
    if (value.toBoolValue() case final bool literal) return literal;
    if (value.toIntValue() case final int literal) return literal;
    if (value.toDoubleValue() case final double literal) return literal;
    if (value.toStringValue() case final String literal) return literal;
    if (value.toListValue() ?? value.toSetValue()?.toList() case final list?) {
      final items = list.map(_jsonDefault).toList();
      return items.contains(null) ? null : List<Object>.unmodifiable(items);
    }
    if (value.toMapValue() case final map?) {
      final entries = <String, Object>{};
      for (final MapEntry(:key, :value) in map.entries) {
        final name = key?.toStringValue();
        final item = value == null ? null : _jsonDefault(value);
        if (name == null || item == null) return null;
        entries[name] = item;
      }
      return Map<String, Object>.unmodifiable(entries);
    }
    return null;
  }

  DtoFileType _fileType(Element field) {
    final limits = _firstAnnotation(
      [field, if (field is FormalParameterElement) ?_declaredField(field)],
      'dart_orpc_annotations',
      'FileLimits',
    );
    if (limits == null) return const DtoFileType();
    final reader = ConstantReader(limits);
    final maxBytes = reader.peek('maxBytes')?.intValue;
    if (maxBytes != null && maxBytes < 1) {
      _fail(
        'DTO "$_dtoName" field "${field.displayName}" has FileLimits maxBytes '
        '$maxBytes; it must be positive',
        field,
      );
    }
    final contentTypes = [
      for (final value in reader.read('contentTypes').listValue)
        value.toStringValue()!.toLowerCase(),
    ];
    for (final contentType in contentTypes) {
      if (!_mediaRange.hasMatch(contentType)) {
        _fail(
          'DTO "$_dtoName" field "${field.displayName}" lists "$contentType" '
          'in FileLimits; use a media type such as "image/png" or "image/*"',
          field,
        );
      }
    }
    return DtoFileType(maxBytes: maxBytes, contentTypes: contentTypes);
  }

  /// The instance field a constructor parameter initializes: the target of
  /// `this.x`, or the same-named field for parameters assigned elsewhere.
  FieldElement? _declaredField(FormalParameterElement parameter) {
    if (parameter case FieldFormalParameterElement(:final field?)) {
      return field;
    }
    final field = _fieldOwner.getField(parameter.displayName);
    return field != null && !field.isStatic ? field : null;
  }

  DtoFieldType _type(DartType type, Element field) {
    if (type is TypeParameterType) {
      final argument = _substitution[type.element];
      if (argument == null) {
        _fail(
          'DTO "$_dtoName" field "${field.displayName}" has the type '
          'parameter "${type.getDisplayString()}" of another declaration',
          field,
        );
      }
      return _type(argument, field);
    }
    if (type is DynamicType || type.isDartCoreObject || type is InvalidType) {
      return const DtoAnyType();
    }
    if (type.isDartCoreString || _isDateTime(type)) {
      return const DtoStringType();
    }
    if (type.isDartCoreInt) return const DtoIntegerType();
    if (type.isDartCoreDouble || type.isDartCoreNum) {
      return const DtoNumberType();
    }
    if (type.isDartCoreBool) return const DtoBooleanType();
    if (type is InterfaceType) {
      if (type.isDartCoreList ||
          type.isDartCoreSet ||
          type.isDartCoreIterable) {
        final element = type.typeArguments.single;
        return DtoListType(
          _type(element, field),
          elementNullable: _isNullable(element),
        );
      }
      if (type.isDartCoreMap) {
        final [key, value] = type.typeArguments;
        if (!key.isDartCoreString) {
          _fail(
            'DTO "$_dtoName" field "${field.displayName}" is a map with '
            '"${key.getDisplayString()}" keys; only String keys can be '
            'described',
            field,
          );
        }
        return DtoMapType(
          _type(value, field),
          valueNullable: _isNullable(value),
        );
      }
      final element = type.element;
      if (isRpcFileType(type)) return _fileType(field);
      if (element is EnumElement) {
        return DtoEnumType(_enumValues(element, field));
      }
      if (isMetadataDtoType(type) ||
          (type.typeArguments.isEmpty && isDto(element))) {
        final reference = element.instantiate(
          typeArguments: type.typeArguments,
          nullabilitySuffix: NullabilitySuffix.none,
        );
        if (!_references.contains(reference)) _references.add(reference);
        return DtoObjectType(dtoComponentName(reference));
      }
    }
    _fail(
      'DTO "$_dtoName" field "${field.displayName}" has type '
      '"${type.getDisplayString()}", which cannot be described; use a JSON '
      'scalar, DateTime, an enum, a List, a String-keyed Map, a @luthor DTO, '
      'a freezed union, or a generic DTO instance',
      field,
    );
  }

  List<Object> _enumValues(EnumElement element, Element field) =>
      jsonEnumValues(
        element,
        fail: (problem) => _fail(
          'DTO "$_dtoName" field "${field.displayName}" uses enum '
          '"${element.displayName}", whose $problem',
          field,
        ),
      );

  DtoFieldConstraints _constraints(List<Element> sources) {
    num? min;
    num? max;
    int? length;
    String? pattern;
    DtoStringFormat? format;
    String? startsWith;
    String? endsWith;
    String? contains;
    var allowedSchemes = const <String>[];
    for (final source in sources) {
      for (final (name, value) in _luthorAnnotations(source)) {
        final reader = ConstantReader(value);
        switch (name) {
          case 'HasMin':
            min = reader.peek('min')?.literalValue as num?;
          case 'HasMax':
            max = reader.peek('max')?.literalValue as num?;
          case 'HasLength':
            length = reader.peek('length')?.intValue;
          case 'MatchRegex':
            pattern = reader.peek('pattern')?.stringValue;
          case 'IsEmail':
            format = DtoStringFormat.email;
          case 'IsDateTime':
            format = DtoStringFormat.dateTime;
          case 'IsUri':
            format = DtoStringFormat.uri;
            allowedSchemes = _allowedSchemes(reader);
          case 'IsUrl':
            format = DtoStringFormat.url;
            allowedSchemes = _allowedSchemes(reader);
          case 'IsUuid':
            format = DtoStringFormat.uuid;
          case 'IsIp':
            format = switch (reader.peek('version')?.objectValue) {
              final version? => switch (version
                  .getField('_name')
                  ?.toStringValue()) {
                'v4' => DtoStringFormat.ipv4,
                'v6' => DtoStringFormat.ipv6,
                _ => DtoStringFormat.ip,
              },
              null => DtoStringFormat.ip,
            };
          case 'IsCuid':
            format = DtoStringFormat.cuid;
          case 'IsCuid2':
            format = DtoStringFormat.cuid2;
          case 'IsEmoji':
            format = DtoStringFormat.emoji;
          case 'StartsWith':
            startsWith = reader.peek('string')?.stringValue;
          case 'EndsWith':
            endsWith = reader.peek('string')?.stringValue;
          case 'Contains':
            contains = reader.peek('string')?.stringValue;
        }
      }
    }
    return DtoFieldConstraints(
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

  List<String> _allowedSchemes(ConstantReader annotation) => [
    for (final scheme
        in annotation.peek('allowedSchemes')?.listValue ?? const <DartObject>[])
      scheme.toStringValue()!,
  ];

  _FieldRename _readFieldRename(DartObject annotation, Element element) =>
      _fieldRename(
        annotation,
        field: 'fieldRename',
        fail: (problem) => _fail('DTO "$_dtoName" uses $problem', element),
      );

  Never _fail(String message, Element element) {
    throw InvalidGenerationSourceError(
      '$message. OpenAPI schema metadata cannot be generated for it.',
      element: element,
    );
  }
}

/// The JSON value of each of [element]'s constants, in declaration order,
/// as json_serializable writes them: a constant's `@JsonValue`, or else its
/// name after the enum's `@JsonEnum(fieldRename:)`.
///
/// Calls [fail] with what cannot be described, such as
/// `@JsonEnum(valueField:) cannot be described`; [fail] must throw.
List<Object> jsonEnumValues(
  EnumElement element, {
  required Never Function(String problem) fail,
}) {
  final jsonEnum = _annotation(element, 'json_annotation', 'JsonEnum');
  final jsonEnumReader = jsonEnum == null ? null : ConstantReader(jsonEnum);
  final valueField = jsonEnumReader?.peek('valueField');
  if (valueField != null && !valueField.isNull) {
    fail('@JsonEnum(valueField:) cannot be described');
  }
  final rename = jsonEnum == null
      ? _FieldRename.none
      : _fieldRename(jsonEnum, field: 'fieldRename', fail: fail);
  return [
    for (final constant in element.constants)
      switch (_annotation(constant, 'json_annotation', 'JsonValue')) {
        final DartObject value => switch (ConstantReader(
          value.getField('value'),
        ).literalValue) {
          final String literal => literal,
          final num literal => literal,
          final bool literal => literal,
          _ => fail(
            '@JsonValue on "${constant.displayName}" is not a String, number '
            'or bool',
          ),
        },
        null => rename.apply(constant.displayName),
      },
  ];
}

/// The rename in [field] of [annotation]: json_serializable's
/// `fieldRename`, or freezed's `unionValueCase`, which share their values.
_FieldRename _fieldRename(
  DartObject annotation, {
  required String field,
  required Never Function(String problem) fail,
}) {
  final value = ConstantReader(annotation).peek(field);
  if (value == null || value.isNull) return _FieldRename.none;
  final name =
      value.objectValue.variable?.displayName ??
      value.objectValue.getField('_name')?.toStringValue();
  return _FieldRename.values.firstWhere(
    (rename) => rename.name == name,
    orElse: () => fail('an unsupported $field "$name"'),
  );
}

/// json_serializable's `FieldRename`, and freezed's `FreezedUnionCase`,
/// applied to Dart identifiers.
enum _FieldRename {
  none,
  kebab,
  snake,
  pascal,
  screamingSnake;

  static final _upperCase = RegExp('[A-Z]');

  String apply(String name) => switch (this) {
    none => name,
    kebab => _separated(name, '-'),
    snake => _separated(name, '_'),
    pascal =>
      name.isEmpty ? name : '${name[0].toUpperCase()}${name.substring(1)}',
    screamingSnake => _separated(name, '_').toUpperCase(),
  };

  static String _separated(String name, String separator) =>
      name.replaceAllMapped(_upperCase, (match) {
        final lower = match.group(0)!.toLowerCase();
        return match.start > 0 ? '$separator$lower' : lower;
      });
}

/// Whether [element] carries an annotation implementing json_annotation's
/// `JsonConverter`.
bool _hasJsonConverter(Element element) {
  for (final annotation in element.metadata.annotations) {
    final type = annotation.computeConstantValue()?.type;
    if (type is! InterfaceType) continue;
    final isConverter = type.element.allSupertypes.any(
      (supertype) =>
          supertype.element.displayName == 'JsonConverter' &&
          supertype.element.library.uri.pathSegments.firstOrNull ==
              'json_annotation',
    );
    if (isConverter) return true;
  }
  return false;
}

bool _isNullable(DartType type) =>
    type.nullabilitySuffix == NullabilitySuffix.question || type is DynamicType;

bool _isDateTime(DartType type) =>
    type is InterfaceType &&
    type.element.displayName == 'DateTime' &&
    type.element.library.isDartCore;

bool _isTrue(ConstantReader? reader, String field) =>
    reader?.peek(field)?.literalValue == true;

bool _isFalse(ConstantReader? reader, String field) =>
    reader?.peek(field)?.literalValue == false;

DartObject? _firstAnnotation(
  List<Element> elements,
  String package,
  String name,
) {
  for (final element in elements) {
    final annotation = _annotation(element, package, name);
    if (annotation != null) return annotation;
  }
  return null;
}

DartObject? _annotation(Element element, String package, String name) {
  for (final (annotationName, value) in _annotationsFrom(element, package)) {
    if (annotationName == name) return value;
  }
  return null;
}

Iterable<(String, DartObject)> _luthorAnnotations(Element element) =>
    _annotationsFrom(element, 'luthor');

Iterable<(String, DartObject)> _annotationsFrom(
  Element element,
  String package,
) sync* {
  for (final annotation in element.metadata.annotations) {
    final value = annotation.computeConstantValue();
    final type = value?.type;
    if (value == null || type is! InterfaceType) continue;
    final library = type.element.library.uri;
    if (library.scheme == 'package' &&
        library.pathSegments.isNotEmpty &&
        library.pathSegments.first == package) {
      yield (type.element.displayName, value);
    }
  }
}

final _mediaRange = RegExp(r'^[a-z0-9!#$&^_.+-]+/([a-z0-9!#$&^_.+-]+|\*)$');
