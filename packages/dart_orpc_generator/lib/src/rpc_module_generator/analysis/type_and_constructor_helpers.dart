part of '../../rpc_module_generator.dart';

String _pathParamWireName(FormalParameterElement parameter) {
  final annotation = _pathParamChecker.firstAnnotationOfExact(parameter);
  if (annotation == null) {
    return parameter.displayName;
  }
  return ConstantReader(annotation).peek('name')?.stringValue ??
      parameter.displayName;
}

String _queryParamWireName(FormalParameterElement parameter) {
  final annotation = _queryParamChecker.firstAnnotationOfExact(parameter);
  if (annotation == null) {
    return parameter.displayName;
  }
  return ConstantReader(annotation).peek('name')?.stringValue ??
      parameter.displayName;
}

bool _isSupportedRestScalarType(String typeCode) {
  return switch (_nonNullableTypeCode(typeCode)) {
    'String' || 'int' || 'double' || 'bool' => true,
    _ => false,
  };
}

bool _usesJsonObjectBodyDecode(String typeCode) {
  return typeCode == 'JsonObject' || typeCode.startsWith('Map<');
}

String _nonNullableTypeCode(String typeCode) {
  return typeCode.endsWith('?')
      ? typeCode.substring(0, typeCode.length - 1)
      : typeCode;
}

ConstructorElement _selectUnnamedConstructor(InterfaceElement element) {
  final constructors = element.constructors
      .where((constructor) => !constructor.isFactory)
      .toList(growable: false);
  if (constructors.isEmpty) {
    throw InvalidGenerationSourceError(
      'Type "${element.displayName}" must declare an unnamed constructor.',
      element: element,
    );
  }

  final unnamedConstructors = constructors
      .where((constructor) {
        final name = constructor.name ?? '';
        return name.isEmpty || name == 'new';
      })
      .toList(growable: false);
  if (unnamedConstructors.length != 1) {
    throw InvalidGenerationSourceError(
      'Type "${element.displayName}" must declare exactly one unnamed constructor.',
      element: element,
    );
  }
  return unnamedConstructors.single;
}

DartType _unwrapFuture(DartType type) {
  if (type is InterfaceType &&
      type.element.name == 'Future' &&
      type.typeArguments.length == 1) {
    return type.typeArguments.single;
  }
  return type;
}

/// Whether [type] is `Future<T>` or `FutureOr<T>`.
bool _isAsyncResultType(DartType type) =>
    type is InterfaceType &&
    (type.isDartAsyncFuture || type.isDartAsyncFutureOr) &&
    type.typeArguments.length == 1;

/// `T` of `Future<T>` or `FutureOr<T>`.
DartType _unwrapAsyncResult(DartType type) =>
    (type as InterfaceType).typeArguments.single;

bool _isFutureType(DartType type) {
  return type is InterfaceType &&
      type.element.name == 'Future' &&
      type.typeArguments.length == 1;
}

bool _isVoidType(DartType type) => type is VoidType;

bool _isJsonValueType(DartType type) {
  if (type.isDartCoreNull) {
    return true;
  }
  if (type is InterfaceType) {
    final name = type.element.name;
    return const {'String', 'bool', 'int', 'double', 'num'}.contains(name);
  }
  return false;
}

/// `T` of an output of type `List<T>` or `List<T>?`, or null for another
/// type.
DartType? _outputListItemType(DartType type) =>
    type is InterfaceType && type.isDartCoreList
    ? type.typeArguments.single
    : null;

/// Whether generated code can encode and decode an output or stream event of
/// [type]: a JSON scalar, a DTO, or a list of either.
bool _supportsOutput(DartType type) {
  final value = _outputListItemType(type) ?? type;
  return _isJsonValueType(value) || _supportsGeneratedOutputCodec(value);
}

_OutputCodecKind _outputCodecKind(DartType type) {
  if (_isVoidType(type)) {
    return _OutputCodecKind.voidValue;
  }
  if (_isJsonValueType(type)) {
    return _OutputCodecKind.jsonValue;
  }
  return _OutputCodecKind.dto;
}

DartType? _streamEventType(DartType type) {
  if (type is InterfaceType &&
      type.element.name == 'Stream' &&
      type.typeArguments.length == 1 &&
      type.nullabilitySuffix == NullabilitySuffix.none) {
    return type.typeArguments.single;
  }
  return null;
}

bool _isRawOrNullableStream(DartType type) {
  return type is InterfaceType &&
      type.element.name == 'Stream' &&
      (type.typeArguments.length != 1 ||
          type.typeArguments.single is DynamicType ||
          type.nullabilitySuffix != NullabilitySuffix.none);
}

bool _isFutureOfStream(DartType type) {
  return type is InterfaceType &&
      type.element.name == 'Future' &&
      type.typeArguments.length == 1 &&
      type.typeArguments.single is InterfaceType &&
      (type.typeArguments.single as InterfaceType).element.name == 'Stream';
}

bool _isRpcContext(DartType type) => _rpcContextChecker.isExactlyType(type);

/// [type] when generated code validates it with `LuthorDtoValidators`,
/// from its schema metadata: a freezed union or a generic DTO instance,
/// which luthor_generator cannot generate validators for.
InterfaceType? _metadataDtoType(DartType type) =>
    type is InterfaceType &&
        type.nullabilitySuffix == NullabilitySuffix.none &&
        isMetadataDtoType(type)
    ? type
    : null;

bool _usesLuthorValidation(DartType type) {
  final element = type.element;
  return element is InterfaceElement &&
      _luthorChecker.hasAnnotationOfExact(element);
}

bool _supportsGeneratedOutputCodec(DartType type) {
  final element = type.element;
  if (element is! InterfaceElement) {
    return false;
  }
  final hasFromJsonConstructor =
      element.getNamedConstructor('fromJson') != null;
  final hasStaticFromJson = element.methods.any(
    (method) => method.isStatic && method.displayName == 'fromJson',
  );
  if (type is InterfaceType &&
      type.typeArguments.isNotEmpty &&
      isGenericDtoClass(element)) {
    return type.typeArguments.every(_supportsGenericArgumentCodec);
  }
  final toJson = element.lookUpMethod(name: 'toJson', library: element.library);
  final hasToJson =
      toJson != null && !toJson.isStatic && toJson.formalParameters.isEmpty;
  return (hasFromJsonConstructor || hasStaticFromJson) && hasToJson;
}

/// Whether generated code can convert a type argument of a generic DTO
/// instance: a non-nullable JSON scalar, DTO, union or generic instance.
bool _supportsGenericArgumentCodec(DartType type) =>
    type.nullabilitySuffix == NullabilitySuffix.none &&
    (type.isDartCoreString ||
        type.isDartCoreInt ||
        type.isDartCoreDouble ||
        type.isDartCoreNum ||
        type.isDartCoreBool ||
        _supportsGeneratedOutputCodec(type));

String _typeKeyFor(DartType type) => type.getDisplayString();

String _dependencyTypeKeyFor(DartType type) {
  final display = type.getDisplayString();
  final suffixLength = switch (type.nullabilitySuffix) {
    NullabilitySuffix.none => 0,
    NullabilitySuffix.question || NullabilitySuffix.star => 1,
  };
  return suffixLength == 0 ? display : display.substring(0, display.length - 1);
}
