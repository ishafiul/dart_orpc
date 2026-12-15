part of '../../rpc_module_generator.dart';

_ResolvedProcedureParameter _resolveProcedureParameter(
  FormalParameterElement parameter, {
  required String methodName,
  required _ResolvedRestRpcInput? restRpcInput,
}) {
  if (_isRpcContext(parameter.type)) {
    return const _ResolvedProcedureParameter.context();
  }
  if (_rpcInputChecker.hasAnnotationOfExact(parameter)) {
    return _ResolvedProcedureParameter.rpcInput(parameter, restRpcInput);
  }
  if (_pathParamChecker.hasAnnotationOfExact(parameter)) {
    return _ResolvedProcedureParameter.path(
      parameter,
      _restValueOfParameter(
        parameter,
        sourceLabel: '@PathParam',
        methodName: methodName,
        allowList: false,
      ),
    );
  }
  if (_queryParamChecker.hasAnnotationOfExact(parameter)) {
    return _ResolvedProcedureParameter.query(
      parameter,
      _restValueOfParameter(
        parameter,
        sourceLabel: '@QueryParam',
        methodName: methodName,
        allowList: true,
      ),
    );
  }
  if (_bodyChecker.hasAnnotationOfExact(parameter)) {
    return _ResolvedProcedureParameter.body(parameter);
  }
  throw InvalidGenerationSourceError(
    'RPC method "$methodName" only supports an optional RpcContext, one @RpcInput parameter, and explicit REST source parameters (@PathParam, @QueryParam, @Body).',
    element: parameter,
  );
}

final class _ResolvedProcedureParameter {
  const _ResolvedProcedureParameter({
    required this.invocationArgument,
    required this.restInvocationParameter,
    required this.metadataParameters,
    required this.supportsRpcGeneration,
  });

  const _ResolvedProcedureParameter.context()
    : this(
        invocationArgument: 'context',
        restInvocationParameter: const _ResolvedInvocationParameter(
          parameterName: 'context',
          source: _InvocationParameterSourceKind.context,
          typeCode: 'RpcContext',
          wireName: null,
          typeName: null,
          typeElement: null,
          usesLuthor: false,
        ),
        metadataParameters: const [],
        supportsRpcGeneration: true,
      );

  factory _ResolvedProcedureParameter.rpcInput(
    FormalParameterElement parameter,
    _ResolvedRestRpcInput? restRpcInput,
  ) {
    return _ResolvedProcedureParameter(
      invocationArgument: 'input',
      restInvocationParameter: _ResolvedInvocationParameter(
        parameterName: parameter.displayName,
        source: _InvocationParameterSourceKind.rpcInput,
        typeCode: parameter.type.getDisplayString(),
        wireName: parameter.displayName,
        typeName: parameter.type.element?.displayName,
        typeElement: parameter.type.element,
        usesLuthor: _usesLuthorValidation(parameter.type),
        metadataDto: _metadataDtoType(parameter.type),
      ),
      metadataParameters: restRpcInput == null
          ? [
              _ResolvedParameter(
                parameterName: parameter.displayName,
                wireName: parameter.displayName,
                source: ProcedureParameterSourceKind.rpcInput,
                typeCode: parameter.type.getDisplayString(),
              ),
            ]
          : restRpcInput.metadataParameters,
      supportsRpcGeneration: true,
    );
  }

  factory _ResolvedProcedureParameter.path(
    FormalParameterElement parameter,
    _RestValue value,
  ) {
    return _resolvedRestParameter(
      parameter,
      value,
      source: _InvocationParameterSourceKind.path,
      wireName: _pathParamWireName(parameter),
      metadataSource: ProcedureParameterSourceKind.path,
    );
  }

  factory _ResolvedProcedureParameter.query(
    FormalParameterElement parameter,
    _RestValue value,
  ) {
    return _resolvedRestParameter(
      parameter,
      value,
      source: _InvocationParameterSourceKind.query,
      wireName: _queryParamWireName(parameter),
      metadataSource: ProcedureParameterSourceKind.query,
    );
  }

  factory _ResolvedProcedureParameter.body(FormalParameterElement parameter) {
    return _ResolvedProcedureParameter(
      invocationArgument: parameter.displayName,
      restInvocationParameter: _ResolvedInvocationParameter(
        parameterName: parameter.displayName,
        source: _InvocationParameterSourceKind.body,
        typeCode: parameter.type.getDisplayString(),
        wireName: parameter.displayName,
        typeName: parameter.type.element?.displayName,
        typeElement: parameter.type.element,
        usesLuthor: _usesLuthorValidation(parameter.type),
        metadataDto: _metadataDtoType(parameter.type),
      ),
      metadataParameters: [
        _ResolvedParameter(
          parameterName: parameter.displayName,
          wireName: parameter.displayName,
          source: ProcedureParameterSourceKind.body,
          typeCode: parameter.type.getDisplayString(),
        ),
      ],
      supportsRpcGeneration: false,
    );
  }

  final String invocationArgument;
  final _ResolvedInvocationParameter restInvocationParameter;
  final List<_ResolvedParameter> metadataParameters;
  final bool supportsRpcGeneration;
}

_ResolvedProcedureParameter _resolvedRestParameter(
  FormalParameterElement parameter,
  _RestValue value, {
  required _InvocationParameterSourceKind source,
  required String wireName,
  required ProcedureParameterSourceKind metadataSource,
}) {
  return _ResolvedProcedureParameter(
    invocationArgument: parameter.displayName,
    restInvocationParameter: _ResolvedInvocationParameter(
      parameterName: parameter.displayName,
      source: source,
      typeCode: parameter.type.getDisplayString(),
      wireName: wireName,
      typeName: parameter.type.element?.displayName,
      typeElement: parameter.type.element,
      usesLuthor: false,
      restValue: value,
    ),
    metadataParameters: [
      _ResolvedParameter(
        parameterName: parameter.displayName,
        wireName: wireName,
        source: metadataSource,
        typeCode: parameter.type.getDisplayString(),
        restValue: value,
      ),
    ],
    supportsRpcGeneration: false,
  );
}

/// What the `@PathParam` or `@QueryParam` [parameter] decodes into.
_RestValue _restValueOfParameter(
  FormalParameterElement parameter, {
  required String sourceLabel,
  required String methodName,
  required bool allowList,
}) {
  Never fail(String problem) => throw InvalidGenerationSourceError(
    'RPC method "$methodName" cannot decode $sourceLabel parameter '
    '"${parameter.displayName}": it uses $problem.',
    element: parameter,
  );
  return _restValueOf(parameter.type, allowList: allowList, fail: fail) ??
      (throw InvalidGenerationSourceError(
        'RPC method "$methodName" only supports '
        '${_supportedRestValueTypes(allowList: allowList)} parameter types '
        'for $sourceLabel.',
        element: parameter,
      ));
}
