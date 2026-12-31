part of '../../rpc_module_generator.dart';

_ResolvedProcedure _buildMethodBinding(
  String namespace,
  MethodElement method, {
  required Map<String, String> availableProviders,
  List<_ResolvedProviderReference> inheritedGuardBindings = const [],
  List<_ResolvedProviderReference> inheritedInterceptorBindings = const [],
  List<_ResolvedCustomMetadata> inheritedCustomMetadata = const [],
  _ResolvedBearerAuth? inheritedBearerAuth,
  _ResolvedApiKeyAuth? inheritedApiKeyAuth,
}) {
  final methodAnnotation = _rpcMethodChecker.firstAnnotationOfExact(method);
  if (methodAnnotation == null) {
    throw InvalidGenerationSourceError(
      'RPC methods must be annotated with @RpcMethod.',
      element: method,
    );
  }

  final annotationReader = ConstantReader(methodAnnotation);
  final methodName = method.displayName;
  final path = _readPathMapping(annotationReader, method);
  final summary = annotationReader.peek('summary')?.stringValue;
  final description = annotationReader.peek('description')?.stringValue;
  final deprecation = _readDeprecation(method);
  final tags = _readTags(annotationReader);
  final errors = _resolveProcedureErrors(method, annotationReader);
  final guardBindings = _mergeProviderReferences(
    inheritedGuardBindings,
    _resolveGuardBindings(
      method,
      availableProviders: availableProviders,
      ownerLabel:
          'method "${method.enclosingElement?.displayName ?? '<unknown>'}.${method.displayName}"',
    ),
  );
  final interceptorBindings = _mergeProviderReferences(
    inheritedInterceptorBindings,
    _resolveInterceptorBindings(
      method,
      availableProviders: availableProviders,
      ownerLabel:
          'method "${method.enclosingElement?.displayName ?? '<unknown>'}.${method.displayName}"',
    ),
  );
  final bearerAuth = _mergeBearerAuth(
    inheritedBearerAuth,
    _readBearerAuth(method, guardBindings: guardBindings),
  );
  final apiKeyAuth = _mergeApiKeyAuth(
    inheritedApiKeyAuth,
    _readApiKeyAuth(method, guardBindings: guardBindings),
    method,
  );
  final customMetadata = [
    ...inheritedCustomMetadata,
    ..._resolveCustomMetadata(
      method,
      ownerLabel:
          'method "${method.enclosingElement?.displayName ?? '<unknown>'}.${method.displayName}"',
    ),
  ];
  final rpcInputParameters = method.formalParameters
      .where((parameter) => _rpcInputChecker.hasAnnotationOfExact(parameter))
      .toList(growable: false);
  final pathParameters = method.formalParameters
      .where((parameter) => _pathParamChecker.hasAnnotationOfExact(parameter))
      .toList(growable: false);
  final queryParameters = method.formalParameters
      .where((parameter) => _queryParamChecker.hasAnnotationOfExact(parameter))
      .toList(growable: false);
  final bodyParameters = method.formalParameters
      .where((parameter) => _bodyChecker.hasAnnotationOfExact(parameter))
      .toList(growable: false);

  if (rpcInputParameters.length > 1) {
    throw InvalidGenerationSourceError(
      'RPC method "$methodName" may declare at most one @RpcInput parameter.',
      element: method,
    );
  }
  if (bodyParameters.length > 1) {
    throw InvalidGenerationSourceError(
      'RPC method "$methodName" may declare at most one @Body parameter.',
      element: method,
    );
  }

  final hasRestSourceParameters =
      pathParameters.isNotEmpty ||
      queryParameters.isNotEmpty ||
      bodyParameters.isNotEmpty;
  _validateMethodSourceAnnotations(
    method,
    methodName: methodName,
    path: path,
    hasRestSourceParameters: hasRestSourceParameters,
    rpcInputParameters: rpcInputParameters,
    pathParameters: pathParameters,
    queryParameters: queryParameters,
  );

  final inputParameter = rpcInputParameters.isEmpty
      ? null
      : rpcInputParameters.single;
  final rpcInputBinding = inputParameter == null
      ? null
      : _readRpcInputBinding(inputParameter);
  if (rpcInputBinding != null && path == null) {
    throw InvalidGenerationSourceError(
      'RPC method "$methodName" may only use @RpcInput(binding: ...) when RpcMethod(path: ...) is declared.',
      element: inputParameter,
    );
  }

  final declaredInputType = inputParameter?.type;
  final inputEventType = declaredInputType == null
      ? null
      : _streamEventType(declaredInputType);
  final takesInputStream = inputEventType != null;
  if (declaredInputType != null && _isRawOrNullableStream(declaredInputType)) {
    throw InvalidGenerationSourceError(
      'RPC method "$methodName" must take a non-nullable Stream<T> with one '
      'input type.',
      element: inputParameter,
    );
  }
  if (inputEventType != null) {
    _validateInputStream(
      method,
      inputParameter!,
      eventType: inputEventType,
      methodName: methodName,
      path: path,
    );
  }
  // A streamed-input procedure decodes, validates and documents each input.
  final inputType = inputEventType ?? declaredInputType;

  if (inputParameter != null) {
    _validateMetadataDtoInput(
      inputType!,
      element: inputParameter,
      methodName: methodName,
    );
    _validateDtoInput(
      inputType,
      element: inputParameter,
      methodName: methodName,
    );
  }
  for (final parameter in bodyParameters) {
    if (parameter.type.isDartCoreList) {
      throw InvalidGenerationSourceError(
        'RPC method "$methodName" takes the list '
        '"${parameter.type.getDisplayString()}" as @Body, which generated '
        'code cannot validate. Take a DTO with a list field instead.',
        element: parameter,
      );
    }
    _validateMetadataDtoInput(
      parameter.type,
      element: parameter,
      methodName: methodName,
    );
  }

  final restRpcInput =
      path != null && inputParameter != null && !hasRestSourceParameters
      ? _resolveRestRpcInput(
          inputParameter,
          path: path,
          methodName: methodName,
          binding: rpcInputBinding,
        )
      : null;
  final invocationDetails = _resolveProcedureInvocationDetails(
    method,
    methodName: methodName,
    restRpcInput: restRpcInput,
  );
  final declaredReturnType = method.returnType;
  final streamType = _streamEventType(declaredReturnType);
  final isStream = streamType != null;
  if (_containsRpcFile(streamType ?? _unwrapFuture(declaredReturnType), {})) {
    throw InvalidGenerationSourceError(
      'RPC method "$methodName" returns files, which responses cannot carry. '
      'RpcFile is for inputs; return a URL or an ID the client can fetch.',
      element: method,
    );
  }
  if (_isFutureOfStream(declaredReturnType)) {
    throw InvalidGenerationSourceError(
      'RPC method "$methodName" must return Stream<T> directly, not Future<Stream<T>>.',
      element: method,
    );
  }
  if (_isRawOrNullableStream(declaredReturnType)) {
    throw InvalidGenerationSourceError(
      'RPC method "$methodName" must return a non-nullable Stream<T> with one event type.',
      element: method,
    );
  }
  if (isStream && _streamEventType(streamType) != null) {
    throw InvalidGenerationSourceError(
      'RPC method "$methodName" may not return a nested Stream<Stream<T>>.',
      element: method,
    );
  }
  if (takesInputStream && !invocationDetails.supportsRpcGeneration) {
    throw InvalidGenerationSourceError(
      'RPC method "$methodName" streams its inputs, so it only supports an '
      'optional RpcContext and the @RpcInput Stream<T> parameter.',
      element: method,
    );
  }
  if (isStream && !invocationDetails.supportsRpcGeneration) {
    throw InvalidGenerationSourceError(
      'Streaming RPC method "$methodName" only supports an optional RpcContext and one @RpcInput parameter.',
      element: method,
    );
  }
  if (isStream && path != null && !path.isSse) {
    throw InvalidGenerationSourceError(
      'Streaming RPC method "$methodName" must use RestMapping.sse or '
      'RestMapping.ssePost when a REST mapping is declared.',
      element: method,
    );
  }
  if (!isStream && path?.isSse == true) {
    throw InvalidGenerationSourceError(
      'Unary RPC method "$methodName" may not use RestMapping.sse or '
      'RestMapping.ssePost.',
      element: method,
    );
  }
  if (streamType != null && !_supportsOutput(streamType)) {
    throw InvalidGenerationSourceError(
      'Streaming RPC method "$methodName" has unsupported event type '
      '"${streamType.getDisplayString()}". Stream events must be JSON-native '
      'values, DTOs with a fromJson constructor or static method and an '
      'instance toJson method, or lists of either.',
      element: method,
    );
  }
  final outputType = streamType ?? _unwrapFuture(declaredReturnType);
  final resumeCursorKey = _readResumeCursorKey(
    method,
    eventType: streamType,
    methodName: methodName,
  );
  if (!isStream && !_isVoidType(outputType) && !_supportsOutput(outputType)) {
    throw InvalidGenerationSourceError(
      'RPC method "$methodName" has unsupported output type '
      '"${outputType.getDisplayString()}". Outputs must be JSON-native values, '
      'void, DTOs with a fromJson constructor or static method and an '
      'instance toJson method, or lists of JSON-native values or DTOs.',
      element: method,
    );
  }
  // A list is encoded and decoded item by item.
  final outputItemType = _outputListItemType(outputType) ?? outputType;
  final outputCodecKind = _outputCodecKind(outputItemType);
  // A nullable output is encoded and decoded as its type unless it is null.
  final outputValueType = method.library.typeSystem.promoteToNonNull(
    outputItemType,
  );
  final generatedOutputType = outputCodecKind == _OutputCodecKind.voidValue
      ? 'Null'
      : outputType.getDisplayString();
  final wireName = annotationReader.peek('name')?.stringValue ?? methodName;

  return _ResolvedProcedure(
    controllerNamespace: namespace,
    methodName: methodName,
    rpcMethod: '$namespace.$wireName',
    guardBindings: guardBindings,
    interceptorBindings: interceptorBindings,
    bearerAuth: bearerAuth,
    apiKeyAuth: apiKeyAuth,
    resumeCursorKey: resumeCursorKey,
    customMetadata: customMetadata,
    path: path,
    summary: summary,
    description: description,
    deprecation: deprecation,
    examples: _readExamples(
      method,
      annotationReader,
      hasInput: method.formalParameters.any(
        (parameter) => !_isRpcContext(parameter.type),
      ),
      hasOutput: outputCodecKind != _OutputCodecKind.voidValue,
    ),
    tags: tags,
    errors: errors,
    parameters: invocationDetails.parameters,
    restInvocationParameters: invocationDetails.restInvocationParameters,
    restRpcInput: restRpcInput,
    hasInput: inputParameter != null,
    inputTypeCode: inputType?.getDisplayString(),
    inputTypeName: inputType?.element?.displayName,
    inputTypeElement: inputType?.element,
    inputParameterName: inputParameter?.displayName,
    inputUsesLuthor: inputType != null && _usesLuthorValidation(inputType),
    inputMetadataDto: inputType == null ? null : _metadataDtoType(inputType),
    takesInputStream: takesInputStream,
    outputType: outputType,
    outputMetadataDto: _metadataDtoType(outputValueType),
    outputTypeCode: generatedOutputType,
    outputIsList: outputItemType != outputType,
    outputItemTypeCode: outputItemType.getDisplayString(),
    outputTypeName:
        outputItemType.element?.displayName ??
        outputItemType.getDisplayString(),
    outputTypeElement: outputItemType.element,
    outputUsesLuthor: _usesLuthorValidation(outputItemType),
    outputCodecKind: outputCodecKind,
    outputIsJsonBytes:
        outputCodecKind == _OutputCodecKind.dto &&
        _rpcJsonBytesChecker.isAssignableFromType(outputValueType),
    returnsFuture: _isFutureType(declaredReturnType),
    isStream: isStream,
    supportsRpcGeneration: invocationDetails.supportsRpcGeneration,
    serverInvocationArguments: invocationDetails.invocationArguments.join(', '),
  );
}

/// The wire name of the event field `@ResumableStream` names on [method].
///
/// The annotation only fits a stream of DTOs whose cursor field is a
/// non-null `String` or `int`, so every event has a cursor to resume from.
String? _readResumeCursorKey(
  MethodElement method, {
  required DartType? eventType,
  required String methodName,
}) {
  final annotation = _resumableStreamChecker.firstAnnotationOfExact(method);
  if (annotation == null) return null;
  Never fail(String reason) => throw InvalidGenerationSourceError(
    '@ResumableStream on "$methodName" $reason',
    element: method,
  );

  if (eventType == null) fail('needs a method that returns Stream<T>.');
  final eventElement = eventType.element;
  if (eventType is! InterfaceType ||
      eventType.nullabilitySuffix != NullabilitySuffix.none ||
      eventElement is! ClassElement ||
      _isJsonValueType(eventType)) {
    fail('needs DTO stream events, not "${eventType.getDisplayString()}".');
  }
  final cursor = ConstantReader(annotation).read('cursor').stringValue;
  final candidate = discoverDtoConstructorParameters(eventElement)
      .where((candidate) => candidate.name == cursor)
      .firstOrNull;
  if (candidate == null) {
    fail(
      'names cursor "$cursor", which is not a field of '
      '"${eventElement.displayName}".',
    );
  }
  final type = candidate.type;
  if (type.nullabilitySuffix != NullabilitySuffix.none ||
      !(type.isDartCoreString || type.isDartCoreInt)) {
    fail(
      'needs cursor "$cursor" to be a non-null String or int, not '
      '"${type.getDisplayString()}".',
    );
  }
  final wireName = _dtoSchemaFields(eventElement).jsonKeys[cursor] ?? cursor;
  if (!_httpToken.hasMatch(wireName)) {
    fail('has cursor JSON key "$wireName", which is not a plain name.');
  }
  return wireName;
}

List<_ResolvedProviderReference> _resolveGuardBindings(
  Element element, {
  required Map<String, String> availableProviders,
  required String ownerLabel,
}) => _resolveProviderReferences(
  element,
  _ProviderListAnnotation.useGuards,
  availableProviders: availableProviders,
  ownerLabel: ownerLabel,
);

List<_ResolvedProviderReference> _resolveInterceptorBindings(
  Element element, {
  required Map<String, String> availableProviders,
  required String ownerLabel,
}) => _resolveProviderReferences(
  element,
  _ProviderListAnnotation.useInterceptors,
  availableProviders: availableProviders,
  ownerLabel: ownerLabel,
);

/// The providers [annotation] names on [element], in order.
List<_ResolvedProviderReference> _resolveProviderReferences(
  Element element,
  _ProviderListAnnotation annotation, {
  required Map<String, String> availableProviders,
  required String ownerLabel,
}) {
  final references = <_ResolvedProviderReference>[];
  final seenTypeKeys = <String>{};
  final label = '@${annotation.annotationName}';
  Never fail(String problem) => throw InvalidGenerationSourceError(
    '$ownerLabel $problem',
    element: element,
  );

  for (final entry in annotation.entriesOn(element)) {
    final type = entry.toTypeValue();
    if (type is! InterfaceType) {
      fail('declares a $label entry that is not a class type.');
    }
    final name = type.element.displayName;
    if (!annotation.accepts(type)) {
      fail(
        'declares "$name" in $label, but it does not '
        '${annotation.requirement}.',
      );
    }
    final typeKey = _typeKeyFor(type);
    if (!seenTypeKeys.add(typeKey)) continue;

    final variableName = availableProviders[typeKey];
    if (variableName == null) {
      fail(
        'declares ${annotation.noun} "$name" in $label, but that '
        '${annotation.noun} is not available as a module provider or '
        'imported exported provider.',
      );
    }
    references.add(
      _ResolvedProviderReference(
        typeKey: typeKey,
        typeName: name,
        variableName: variableName,
      ),
    );
  }
  return references;
}

_ResolvedBearerAuth? _readBearerAuth(
  Element element, {
  required List<_ResolvedProviderReference> guardBindings,
}) {
  final annotation = _bearerAuthChecker.firstAnnotationOfExact(element);
  if (annotation == null) return null;

  final reader = ConstantReader(annotation);
  final guardType = reader.read('guard').typeValue;
  final guardKey = _typeKeyFor(guardType);
  if (!guardBindings.any((binding) => binding.typeKey == guardKey)) {
    throw InvalidGenerationSourceError(
      'BearerAuth guard must also be declared in @UseGuards on "${element.displayName}".',
      element: element,
    );
  }
  return _ResolvedBearerAuth(required: reader.read('required').boolValue);
}

/// The controller's guards run before the method's, so the token is required
/// when either declaration requires it.
_ResolvedBearerAuth? _mergeBearerAuth(
  _ResolvedBearerAuth? inherited,
  _ResolvedBearerAuth? local,
) => inherited != null && inherited.required ? inherited : local ?? inherited;

final _httpToken = RegExp(r"^[!#$%&'*+.^_`|~0-9A-Za-z-]+$");
final _schemeName = RegExp(r'^[A-Za-z0-9._-]+$');

/// The `@ApiKeyAuth` of [element], whose guard must be in [guardBindings].
_ResolvedApiKeyAuth? _readApiKeyAuth(
  Element element, {
  required List<_ResolvedProviderReference> guardBindings,
}) {
  final annotation = _apiKeyAuthChecker.firstAnnotationOfExact(element);
  if (annotation == null) return null;
  final reader = ConstantReader(annotation);
  Never fail(String reason) => throw InvalidGenerationSourceError(
    '@ApiKeyAuth on "${element.displayName}" $reason',
    element: element,
  );

  final guardKey = _typeKeyFor(reader.read('guard').typeValue);
  if (!guardBindings.any((binding) => binding.typeKey == guardKey)) {
    fail('needs its guard declared in @UseGuards too.');
  }
  final header = reader.read('header').stringValue.toLowerCase();
  if (!_httpToken.hasMatch(header)) {
    fail('has header "$header", which is not a valid HTTP header name.');
  }
  final scheme = reader.read('scheme').stringValue;
  if (!_schemeName.hasMatch(scheme) || scheme == 'bearerAuth') {
    fail(
      'has scheme "$scheme". Scheme names use letters, digits, ".", "_" '
      'and "-", and "bearerAuth" is taken by @BearerAuth.',
    );
  }
  return _ResolvedApiKeyAuth(
    scheme: scheme,
    header: header,
    required: reader.read('required').boolValue,
  );
}

/// The method's `@ApiKeyAuth`, else its controller's. A method may only
/// repeat the controller's scheme for the same header, and can't make a key
/// optional that the controller's guard requires.
_ResolvedApiKeyAuth? _mergeApiKeyAuth(
  _ResolvedApiKeyAuth? inherited,
  _ResolvedApiKeyAuth? local,
  Element method,
) {
  if (inherited != null &&
      local != null &&
      inherited.scheme == local.scheme &&
      inherited.header != local.header) {
    throw InvalidGenerationSourceError(
      '@ApiKeyAuth on "${method.displayName}" uses scheme '
      '"${local.scheme}" for header "${local.header}", but its controller '
      'uses it for "${inherited.header}".',
      element: method,
    );
  }
  if (inherited != null &&
      inherited.required &&
      inherited.scheme == local?.scheme) {
    return inherited;
  }
  return local ?? inherited;
}

/// The controller's references, then its method's, each type once.
List<_ResolvedProviderReference> _mergeProviderReferences(
  List<_ResolvedProviderReference> inherited,
  List<_ResolvedProviderReference> local,
) {
  final merged = <_ResolvedProviderReference>[];
  final seenTypeKeys = <String>{};

  for (final reference in [...inherited, ...local]) {
    if (seenTypeKeys.add(reference.typeKey)) merged.add(reference);
  }

  return merged;
}

List<_ResolvedCustomMetadata> _resolveCustomMetadata(
  Element element, {
  required String ownerLabel,
}) {
  final resolvedMetadata = <_ResolvedCustomMetadata>[];

  for (final annotation in element.metadata.annotations) {
    final annotationElement = annotation.element?.enclosingElement;
    if (annotationElement is! InterfaceElement) {
      continue;
    }

    final metadataAnnotation = _rpcMetadataChecker.firstAnnotationOfExact(
      annotationElement,
    );
    if (metadataAnnotation == null) {
      continue;
    }

    final annotationValue = annotation.computeConstantValue();
    if (annotationValue == null) {
      throw InvalidGenerationSourceError(
        '$ownerLabel declares @${annotationElement.displayName}, but that metadata annotation could not be resolved as a constant.',
        element: element,
      );
    }

    final metadataKey = ConstantReader(metadataAnnotation)
        .read('key')
        .stringValue;
    resolvedMetadata.add(
      _ResolvedCustomMetadata(
        key: metadataKey,
        value: _serializeCustomMetadataAnnotation(
          annotationValue,
          annotationElement,
          ownerLabel: ownerLabel,
          metadataKey: metadataKey,
          sourceElement: element,
        ),
      ),
    );
  }

  return resolvedMetadata;
}

JsonObject _serializeCustomMetadataAnnotation(
  DartObject annotationValue,
  InterfaceElement annotationElement, {
  required String ownerLabel,
  required String metadataKey,
  required Element sourceElement,
}) {
  final serialized = <String, Object?>{};

  for (final field in annotationElement.fields) {
    // Fields synthesized from getters have no declaration of their own.
    if (field.isStatic ||
        !(field.isOriginDeclaration ||
            field.isOriginDeclaringFormalParameter)) {
      continue;
    }
    final fieldName = field.displayName;
    final fieldValue = _readJsonConstant(
      annotationValue.getField(fieldName),
      fail: (problem) => throw InvalidGenerationSourceError(
        '$ownerLabel declares @RpcMetadata("$metadataKey") via field "$fieldName" with $problem',
        element: sourceElement,
      ),
    );

    if (fieldValue != null) {
      serialized[fieldName] = fieldValue;
    }
  }

  return serialized;
}

/// The JSON value of the constant [value]; [fail] is given what is wrong with
/// one that is not JSON.
Object? _readJsonConstant(
  DartObject? value, {
  required Never Function(String problem) fail,
}) {
  if (value == null || value.isNull) {
    return null;
  }

  final boolValue = value.toBoolValue();
  if (boolValue != null) {
    return boolValue;
  }

  final intValue = value.toIntValue();
  if (intValue != null) {
    return intValue;
  }

  final doubleValue = value.toDoubleValue();
  if (doubleValue != null) {
    return doubleValue;
  }

  final stringValue = value.toStringValue();
  if (stringValue != null) {
    return stringValue;
  }

  final listValue = value.toListValue();
  if (listValue != null) {
    return [for (final item in listValue) _readJsonConstant(item, fail: fail)];
  }

  final mapValue = value.toMapValue();
  if (mapValue != null) {
    final serialized = <String, Object?>{};
    for (final entry in mapValue.entries) {
      final mapKey = entry.key?.toStringValue();
      if (mapKey == null) {
        fail('a non-string map key.');
      }

      serialized[mapKey] = _readJsonConstant(entry.value, fail: fail);
    }
    return serialized;
  }

  fail(
    'a value that is not JSON-like. Supported values are null, bool, num, String, List, and Map<String, ...>.',
  );
}

/// The message of [method]'s `@Deprecated`, or `null` without one.
String? _readDeprecation(MethodElement method) {
  for (final annotation in method.metadata.annotations) {
    if (!annotation.isDeprecated) continue;
    return annotation
            .computeConstantValue()
            ?.getField('message')
            ?.toStringValue() ??
        '';
  }
  return null;
}

/// The `RpcMethod.examples` of [method], checked against whether it takes an
/// input and returns an output.
List<ProcedureExampleMetadata> _readExamples(
  MethodElement method,
  ConstantReader annotationReader, {
  required bool hasInput,
  required bool hasOutput,
}) {
  final examples = <ProcedureExampleMetadata>[];
  final names = <String>{};
  for (final value
      in annotationReader.peek('examples')?.listValue ?? const <DartObject>[]) {
    final reader = ConstantReader(value);
    final name = reader.read('name').stringValue;
    Never fail(String problem) => throw InvalidGenerationSourceError(
      'RPC method "${method.displayName}" declares the example "$name" with '
      '$problem',
      element: method,
    );
    if (!names.add(name)) fail('a name another of its examples has.');
    final input = _readJsonConstant(value.getField('input'), fail: fail);
    final output = _readJsonConstant(value.getField('output'), fail: fail);
    if (input != null && !hasInput) fail('an input, but it takes none.');
    if (output != null && !hasOutput) fail('an output, but it returns none.');
    examples.add(
      ProcedureExampleMetadata(
        name,
        summary: reader.peek('summary')?.stringValue,
        input: input,
        output: output,
      ),
    );
  }
  return examples;
}

_ResolvedPathMapping? _readPathMapping(
  ConstantReader annotationReader,
  MethodElement method,
) {
  final pathReader = annotationReader.peek('path');
  if (pathReader == null || pathReader.isNull) {
    return null;
  }
  final status = pathReader.peek('statusCode')?.isNull == false
      ? pathReader.read('statusCode').intValue
      : null;
  final headers = <String, String>{
    for (final entry in (pathReader.peek('headers')?.mapValue ?? {}).entries)
      entry.key!.toStringValue()!: entry.value!.toStringValue()!,
  };
  if (status != null && (status < 200 || status > 599)) {
    throw InvalidGenerationSourceError(
      'REST response status must be between 200 and 599.',
    );
  }
  if (headers.entries.any(
    (entry) =>
        entry.key.isEmpty ||
        entry.key.contains(RegExp(r"[^!#$%&'*+.^_`|~0-9A-Za-z-]")) ||
        entry.value.contains(RegExp(r'[\r\n]')),
  )) {
    throw InvalidGenerationSourceError(
      'REST response headers must be valid HTTP headers.',
    );
  }
  if (pathReader.read('isSse').boolValue && status != null && status != 200) {
    throw InvalidGenerationSourceError('SSE response status must be 200.');
  }
  final RestRoutePattern route;
  try {
    route = parseRestRoutePattern(pathReader.read('rawPath').stringValue);
  } on RestRouteTemplateException catch (error) {
    throw InvalidGenerationSourceError(
      'RPC method "${method.displayName}" declares an invalid REST path. '
      '${error.message}',
      element: method,
    );
  }
  if (route.collisionPath == '/rpc' ||
      route.collisionPath.startsWith('/rpc/')) {
    throw InvalidGenerationSourceError(
      'REST path "${route.path}" is reserved: /rpc and the paths under it '
      'serve RPC calls.',
    );
  }
  return _ResolvedPathMapping(
    statusCode: status,
    headers: headers,
    method: pathReader.read('method').stringValue,
    route: route,
    isSse: pathReader.read('isSse').boolValue,
  );
}

List<String> _readTags(ConstantReader annotationReader) {
  final tagsReader = annotationReader.peek('tags');
  if (tagsReader == null || tagsReader.isNull) {
    return const [];
  }
  return tagsReader.listValue
      .map((tag) => ConstantReader(tag).stringValue)
      .toList(growable: false);
}

/// Whether [type] is or holds an `RpcFile`, through lists, maps and DTO
/// fields.
bool _containsRpcFile(DartType type, Set<InterfaceElement> visited) {
  if (isRpcFileType(type)) return true;
  if (type is! InterfaceType) return false;
  if (type.typeArguments.any(
    (argument) => _containsRpcFile(argument, visited),
  )) {
    return true;
  }
  final element = type.element;
  if (element.library.isInSdk || !visited.add(element)) return false;
  return discoverDtoConstructorParameters(element)
      .any((candidate) => _containsRpcFile(candidate.type, visited));
}

/// Fails for a `Stream<T>` input that cannot be served: streamed inputs only
/// travel over WebSocket RPC, as DTOs that carry no files.
void _validateInputStream(
  MethodElement method,
  FormalParameterElement parameter, {
  required DartType eventType,
  required String methodName,
  required _ResolvedPathMapping? path,
}) {
  Never fail(String reason) => throw InvalidGenerationSourceError(
    'RPC method "$methodName" streams its inputs, $reason',
    element: parameter,
  );

  if (path != null) {
    fail(
      'which only WebSocket RPC carries. Remove RpcMethod(path: ...): REST '
      'and SSE cannot stream request bodies.',
    );
  }
  if (_resumableStreamChecker.hasAnnotationOfExact(method)) {
    fail(
      'so it cannot be a @ResumableStream: inputs already sent are not '
      'replayed after a reconnect.',
    );
  }
  if (_streamEventType(eventType) != null ||
      _isRawOrNullableStream(eventType)) {
    fail('and may not take a nested Stream<Stream<T>>.');
  }
  if (_containsRpcFile(eventType, {})) {
    fail(
      'which WebSocket frames carry as JSON only, so they cannot hold files. '
      'Upload files with a unary procedure over HttpRpcTransport.',
    );
  }
  if (eventType.nullabilitySuffix != NullabilitySuffix.none ||
      _isJsonValueType(eventType) ||
      (_metadataDtoType(eventType) == null &&
          !_supportsGeneratedOutputCodec(eventType))) {
    fail(
      'but "${eventType.getDisplayString()}" is not a non-nullable DTO with a '
      'fromJson constructor or static method and an instance toJson method.',
    );
  }
}

/// Fails for `@RpcInput` types that generated code cannot send and decode:
/// everything but a non-nullable DTO.
void _validateDtoInput(
  DartType type, {
  required Element element,
  required String methodName,
}) {
  if (type.nullabilitySuffix == NullabilitySuffix.none &&
      !_isJsonValueType(type) &&
      _supportsGeneratedOutputCodec(type)) {
    return;
  }
  throw InvalidGenerationSourceError(
    'RPC method "$methodName" has unsupported @RpcInput type '
    '"${type.getDisplayString()}". Inputs must be non-nullable DTOs with a '
    'fromJson constructor or static method and an instance toJson method. '
    'Put lists and optional values in fields of a DTO.',
    element: element,
  );
}

/// Fails for input types that generated code cannot validate from their
/// schema metadata: generic DTO instances, which only describe outputs, and
/// nullable unions.
void _validateMetadataDtoInput(
  DartType type, {
  required Element element,
  required String methodName,
}) {
  if (type is! InterfaceType || !isMetadataDtoType(type)) return;
  if (type.typeArguments.isNotEmpty) {
    throw InvalidGenerationSourceError(
      'RPC method "$methodName" takes the generic DTO '
      '"${type.getDisplayString()}" as input. Generic DTOs describe outputs '
      'only; declare a concrete input DTO.',
      element: element,
    );
  }
  if (type.nullabilitySuffix != NullabilitySuffix.none) {
    throw InvalidGenerationSourceError(
      'RPC method "$methodName" takes the nullable union DTO '
      '"${type.getDisplayString()}" as input. Union inputs must be '
      'non-nullable.',
      element: element,
    );
  }
}
