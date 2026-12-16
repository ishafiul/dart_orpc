part of '../../rpc_module_generator.dart';

_ResolvedRestRpcInput _resolveRestRpcInput(
  FormalParameterElement inputParameter, {
  required _ResolvedPathMapping path,
  required String methodName,
  _ResolvedRpcInputDetails? binding,
}) {
  final metadataDto = _metadataDtoType(inputParameter.type);
  if (metadataDto != null && !hasRpcFileFields(metadataDto.element)) {
    return _resolveWholeBodyRestRpcInput(
      inputParameter,
      path: path,
      methodName: methodName,
      binding: binding,
    );
  }
  final inputFields = _resolveDtoFields(
    inputParameter.type,
    methodName: methodName,
  );
  if (inputFields.isEmpty) {
    throw InvalidGenerationSourceError(
      'REST-enabled RPC method "$methodName" could not infer fields from input DTO "${inputParameter.type.getDisplayString()}".',
      element: inputParameter,
    );
  }

  final fieldByName = {for (final field in inputFields) field.name: field};
  final routeParameters = path.route.parameterNames;
  final effectiveDetails = _mergeRpcInputDetails(
    _rpcInputBindingFromDtoFields(inputFields),
    binding,
  );
  _validateRpcInputDetails(
    effectiveDetails,
    fieldByName: fieldByName,
    routeParameters: routeParameters,
    methodName: methodName,
    element: inputParameter,
  );
  _validateFileFieldSources(
    effectiveDetails,
    fieldByName: fieldByName,
    path: path,
    methodName: methodName,
    element: inputParameter,
  );

  final explicitSourceByField = <String, _ResolvedRpcInputField>{
    for (final binding in [
      ...effectiveDetails.path,
      ...effectiveDetails.query,
      ...effectiveDetails.headers,
      ...effectiveDetails.body,
    ])
      binding.fieldName: binding,
  };
  final pathFields = _resolveRestPathFields(
    routeParameters,
    path: path,
    fieldByName: fieldByName,
    explicitSourceByField: explicitSourceByField,
    effectiveDetails: effectiveDetails,
    methodName: methodName,
    inputParameter: inputParameter,
  );
  final queryFields = _resolveRestInputFieldBindings(
    effectiveDetails.query,
    fieldByName: fieldByName,
    sourceLabel: 'query parameter',
    methodName: methodName,
    element: inputParameter,
  );
  final headerFields = _resolveRestInputFieldBindings(
    effectiveDetails.headers,
    fieldByName: fieldByName,
    sourceLabel: 'header',
    methodName: methodName,
    element: inputParameter,
  );
  final explicitBodyFields = _resolveRestInputFieldBindings(
    effectiveDetails.body,
    fieldByName: fieldByName,
    sourceLabel: 'body',
    methodName: methodName,
    element: inputParameter,
    allowCustomWireName: false,
    requiresScalar: false,
  );

  final boundFieldNames = {
    ...pathFields.map((field) => field.name),
    ...queryFields.map((field) => field.name),
    ...headerFields.map((field) => field.name),
    ...explicitBodyFields.map((field) => field.name),
  };
  final remainingFields = inputFields
      .where((field) => !boundFieldNames.contains(field.name))
      .toList(growable: false);

  return _buildResolvedRestRpcInput(
    inputParameter,
    path: path,
    methodName: methodName,
    pathFields: pathFields,
    queryFields: queryFields,
    headerFields: headerFields,
    explicitBodyFields: explicitBodyFields,
    remainingFields: remainingFields,
  );
}

/// Fails when a file field would come from anywhere but the multipart body.
void _validateFileFieldSources(
  _ResolvedRpcInputDetails details, {
  required Map<String, _ResolvedDtoField> fieldByName,
  required _ResolvedPathMapping path,
  required String methodName,
  required Element element,
}) {
  bool isFile(String fieldName) => switch (fieldByName[fieldName]?.type) {
    InterfaceType(isDartCoreList: true, typeArguments: [final item]) =>
      isRpcFileType(item),
    final type? => isRpcFileType(type),
    null => false,
  };

  final httpMethod = path.method.toUpperCase();
  if ((httpMethod == 'GET' || httpMethod == 'DELETE') &&
      fieldByName.keys.any(isFile)) {
    throw InvalidGenerationSourceError(
      'RPC method "$methodName" takes files, so its REST mapping needs a body: '
      'use POST, PUT or PATCH instead of ${path.method}.',
      element: element,
    );
  }
  final routeParameters = path.route.parameterNames.toSet();
  for (final (source, fieldNames) in [
    ('path', [...routeParameters, for (final b in details.path) b.fieldName]),
    ('query', [for (final binding in details.query) binding.fieldName]),
    ('headers', [for (final binding in details.headers) binding.fieldName]),
  ]) {
    for (final fieldName in fieldNames) {
      if (isFile(fieldName)) {
        throw InvalidGenerationSourceError(
          'REST-enabled RPC method "$methodName" binds file field "$fieldName" '
          'to $source; files can only be in the body.',
          element: element,
        );
      }
    }
  }
}

List<_ResolvedRestInputField> _resolveRestPathFields(
  List<String> routeParameters, {
  required _ResolvedPathMapping path,
  required Map<String, _ResolvedDtoField> fieldByName,
  required Map<String, _ResolvedRpcInputField> explicitSourceByField,
  required _ResolvedRpcInputDetails effectiveDetails,
  required String methodName,
  required FormalParameterElement inputParameter,
}) {
  final explicitPathByWireName = {
    for (final binding in effectiveDetails.path) binding.wireName: binding,
  };
  final pathFields = <_ResolvedRestInputField>[];
  for (final routeParameter in routeParameters) {
    final explicitPathBinding = explicitPathByWireName[routeParameter];
    if (explicitPathBinding != null) {
      pathFields.add(
        _resolvePathFieldFromBinding(
          explicitPathBinding,
          fieldByName: fieldByName,
          methodName: methodName,
          element: inputParameter,
        ),
      );
      continue;
    }

    final conflictingBinding = explicitSourceByField[routeParameter];
    if (conflictingBinding != null && conflictingBinding.source != 'path') {
      throw InvalidGenerationSourceError(
        'REST-enabled RPC method "$methodName" binds DTO field "$routeParameter" from ${conflictingBinding.source}, but route "${path.path}" requires it as a path parameter.',
        element: inputParameter,
      );
    }
    final field = fieldByName[routeParameter];
    if (field == null) {
      throw InvalidGenerationSourceError(
        'REST-enabled RPC method "$methodName" must declare input DTO field "$routeParameter" required by route "${path.path}".',
        element: inputParameter,
      );
    }
    pathFields.add(
      _ResolvedRestInputField(
        name: field.name,
        jsonKey: field.jsonKey,
        typeCode: field.typeCode,
        wireName: routeParameter,
        schema: field.schema,
        value: _restValueOfField(
          field,
          sourceLabel: 'path parameter',
          methodName: methodName,
          element: inputParameter,
        ),
      ),
    );
  }
  return pathFields;
}

List<_ResolvedRestInputField> _resolveRestInputFieldBindings(
  List<_ResolvedRpcInputField> bindings, {
  required Map<String, _ResolvedDtoField> fieldByName,
  required String sourceLabel,
  required String methodName,
  required Element element,
  bool allowCustomWireName = true,
  bool requiresScalar = true,
}) {
  return [
    for (final binding in bindings)
      _resolveRestInputFieldBinding(
        binding,
        fieldByName: fieldByName,
        sourceLabel: sourceLabel,
        methodName: methodName,
        element: element,
        allowCustomWireName: allowCustomWireName,
        requiresScalar: requiresScalar,
      ),
  ];
}

/// The REST input of a union DTO: the whole JSON request body, since which
/// fields exist depends on the variant.
_ResolvedRestRpcInput _resolveWholeBodyRestRpcInput(
  FormalParameterElement inputParameter, {
  required _ResolvedPathMapping path,
  required String methodName,
  _ResolvedRpcInputDetails? binding,
}) {
  final typeCode = inputParameter.type.getDisplayString();
  final httpMethod = path.method.toUpperCase();
  final problem = switch (null) {
    _ when httpMethod == 'GET' || httpMethod == 'DELETE' =>
      'a ${path.method} route, which has no request body',
    _ when path.route.parameterNames.isNotEmpty =>
      'path parameters, which cannot bind fields of a union',
    _ when binding != null =>
      '@RpcInput(binding: ...), which cannot bind fields of a union',
    _ => null,
  };
  if (problem != null) {
    throw InvalidGenerationSourceError(
      'REST-enabled RPC method "$methodName" takes the union DTO "$typeCode" '
      'as input on $problem. A union input is the whole JSON body of a '
      'POST, PUT or PATCH route.',
      element: inputParameter,
    );
  }
  return _ResolvedRestRpcInput(
    parameterName: inputParameter.displayName,
    mode: _ResolvedRestRpcInputMode.body,
    pathFields: const [],
    queryFields: const [],
    headerFields: const [],
    bodyFields: const [],
    wholeBody: true,
    metadataParameters: [
      _ResolvedParameter(
        parameterName: inputParameter.displayName,
        wireName: inputParameter.displayName,
        source: ProcedureParameterSourceKind.body,
        typeCode: typeCode,
      ),
    ],
  );
}
