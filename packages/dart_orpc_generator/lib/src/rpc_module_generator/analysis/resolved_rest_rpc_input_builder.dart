part of '../../rpc_module_generator.dart';

_ResolvedRestRpcInput _buildResolvedRestRpcInput(
  FormalParameterElement inputParameter, {
  required _ResolvedPathMapping path,
  required String methodName,
  required List<_ResolvedRestInputField> pathFields,
  required List<_ResolvedRestInputField> queryFields,
  required List<_ResolvedRestInputField> headerFields,
  required List<_ResolvedRestInputField> explicitBodyFields,
  required List<_ResolvedDtoField> remainingFields,
}) {
  _ensureJsonKeysMatchFieldNames(
    pathFields,
    'path parameter',
    methodName,
    inputParameter,
  );
  _ensureJsonKeysMatchFieldNames(
    queryFields,
    'query parameter',
    methodName,
    inputParameter,
  );
  _ensureJsonKeysMatchFieldNames(
    headerFields,
    'header',
    methodName,
    inputParameter,
  );
  final httpMethod = path.method.toUpperCase();
  if (httpMethod == 'GET' || httpMethod == 'DELETE') {
    if (explicitBodyFields.isNotEmpty) {
      throw InvalidGenerationSourceError(
        'REST-enabled RPC method "$methodName" may not bind @RpcInput(binding: ...) body fields for ${path.method} routes.',
        element: inputParameter,
      );
    }
    final inferredFields = [
      for (final field in remainingFields)
        _ResolvedRestInputField(
          name: field.name,
          jsonKey: field.jsonKey,
          typeCode: field.typeCode,
          wireName: field.name,
          schema: field.schema,
          value: _restValueOfField(
            field,
            sourceLabel: 'query parameter',
            methodName: methodName,
            element: inputParameter,
          ),
        ),
    ];
    _ensureJsonKeysMatchFieldNames(
      inferredFields,
      'query parameter',
      methodName,
      inputParameter,
    );
    final inferredQueryFields = [...queryFields, ...inferredFields];
    return _ResolvedRestRpcInput(
      parameterName: inputParameter.displayName,
      mode: _ResolvedRestRpcInputMode.query,
      pathFields: pathFields,
      queryFields: inferredQueryFields,
      headerFields: headerFields,
      bodyFields: const [],
      metadataParameters: _buildRestMetadataParameters(
        inputParameter.displayName,
        pathFields: pathFields,
        queryFields: inferredQueryFields,
        headerFields: headerFields,
        includeBody: false,
        bodyTypeCode: inputParameter.type.getDisplayString(),
      ),
    );
  }

  final bodyFields = [
    ...explicitBodyFields,
    for (final field in remainingFields)
      _ResolvedRestInputField(
        name: field.name,
        jsonKey: field.jsonKey,
        typeCode: field.typeCode,
        wireName: field.name,
        schema: field.schema,
      ),
  ];
  return _ResolvedRestRpcInput(
    parameterName: inputParameter.displayName,
    mode: _ResolvedRestRpcInputMode.body,
    pathFields: pathFields,
    queryFields: queryFields,
    headerFields: headerFields,
    bodyFields: bodyFields,
    metadataParameters: _buildRestMetadataParameters(
      inputParameter.displayName,
      pathFields: pathFields,
      queryFields: queryFields,
      headerFields: headerFields,
      includeBody: bodyFields.isNotEmpty,
      bodyTypeCode: inputParameter.type.getDisplayString(),
    ),
  );
}

List<_ResolvedParameter> _buildRestMetadataParameters(
  String parameterName, {
  required List<_ResolvedRestInputField> pathFields,
  required List<_ResolvedRestInputField> queryFields,
  required List<_ResolvedRestInputField> headerFields,
  required bool includeBody,
  required String bodyTypeCode,
}) {
  return [
    for (final field in pathFields)
      _ResolvedParameter(
        parameterName: field.name,
        wireName: field.wireName,
        source: ProcedureParameterSourceKind.path,
        typeCode: field.typeCode,
        restValue: field.value,
        schema: field.schema,
      ),
    for (final field in queryFields)
      _ResolvedParameter(
        parameterName: field.name,
        wireName: field.wireName,
        source: ProcedureParameterSourceKind.query,
        typeCode: field.typeCode,
        restValue: field.value,
        schema: field.schema,
      ),
    for (final field in headerFields)
      _ResolvedParameter(
        parameterName: field.name,
        wireName: field.wireName,
        source: ProcedureParameterSourceKind.header,
        typeCode: field.typeCode,
        restValue: field.value,
        schema: field.schema,
      ),
    if (includeBody)
      _ResolvedParameter(
        parameterName: parameterName,
        wireName: parameterName,
        source: ProcedureParameterSourceKind.body,
        typeCode: bodyTypeCode,
      ),
  ];
}

/// REST bindings, OpenAPI request bodies and generated clients address
/// path, query and header fields by Dart name, so their JSON keys must match.
void _ensureJsonKeysMatchFieldNames(
  List<_ResolvedRestInputField> fields,
  String sourceLabel,
  String methodName,
  Element element,
) {
  for (final field in fields) {
    if (field.jsonKey == field.name) continue;
    throw InvalidGenerationSourceError(
      'REST-enabled RPC method "$methodName" binds DTO field "${field.name}" '
      'from a $sourceLabel, but its JSON key is "${field.jsonKey}". '
      'Fields bound outside the request body must keep their Dart name as '
      'their JSON key; remove the JsonKey name or field rename, or move the '
      'field to the body.',
      element: element,
    );
  }
}
