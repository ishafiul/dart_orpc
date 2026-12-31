part of '../../rpc_module_generator.dart';

String _escapeDartString(String value) {
  return value
      .replaceAll('\\', r'\\')
      .replaceAll("'", r"\'")
      .replaceAll('\n', r'\n')
      .replaceAll('\r', r'\r')
      .replaceAll('\$', r'\$');
}

String _decodeInputExpression(
  _ResolvedProcedure procedure, {
  required String dtoValidators,
}) {
  if (!procedure.hasInput) {
    return '(rawInput) => expectNoRpcInput(rawInput, context: \'RPC method "${_escapeDartString(procedure.rpcMethod)}"\')';
  }
  if (procedure.inputMetadataDto case final type?) {
    return '(rawInput) => ${_metadataDtoDecode(type, input: 'rawInput', label: procedure.rpcMethod, dtoValidators: dtoValidators)}';
  }
  if (procedure.inputUsesLuthor) {
    return '(rawInput) => decodeRpcInputWithLuthor<${procedure.inputTypeCode!}>(rawInput: rawInput, method: \'${_escapeDartString(procedure.rpcMethod)}\', validate: \$${procedure.inputTypeName!}Validate)';
  }
  return '(rawInput) => ${procedure.inputTypeCode!}.fromJson(Map<String, dynamic>.from(expectJsonObject(rawInput, context: \'RPC method "${_escapeDartString(procedure.rpcMethod)}" input\')))';
}

/// The encoder every transport uses for this procedure's output: RPC, REST,
/// streams and WebSocket all share it, so their JSON cannot differ.
String _encodeOutputExpression(
  _ResolvedProcedure procedure, {
  required String dtoValidators,
}) {
  if (procedure.outputCodecKind == _OutputCodecKind.voidValue) {
    return '(_) => null';
  }
  return '(output) => ${_encodedOutput(procedure, 'output', dtoValidators: dtoValidators)}';
}

/// The expression that encodes [variable], decided at generation time.
String _encodedOutput(
  _ResolvedProcedure procedure,
  String variable, {
  required String dtoValidators,
}) {
  if (procedure.outputCodecKind == _OutputCodecKind.voidValue) {
    return 'null';
  }
  if (procedure.outputCodecKind == _OutputCodecKind.jsonValue) {
    return variable;
  }
  // Encoded JSON is written as is, and so is null.
  if (procedure.outputIsJsonBytes && !procedure.outputUsesLuthor) {
    return variable;
  }
  final value = procedure.outputIsList ? 'item' : variable;
  final encoded = _unlessNull(
    value,
    typeCode: procedure.outputItemTypeCode,
    _encodedDtoOutput(procedure, value, dtoValidators: dtoValidators),
  );
  if (!procedure.outputIsList) return encoded;
  return _unlessNull(
    variable,
    typeCode: procedure.outputTypeCode,
    '[for (final item in $variable) $encoded]',
  );
}

/// [expression], or null when [variable] is and its [typeCode] allows it.
String _unlessNull(
  String variable,
  String expression, {
  required String typeCode,
}) => typeCode.endsWith('?')
    ? '$variable == null ? null : $expression'
    : expression;

/// The expression that encodes [variable], a DTO that is not null.
String _encodedDtoOutput(
  _ResolvedProcedure procedure,
  String variable, {
  required String dtoValidators,
}) {
  final typeCode = _nonNullableTypeCode(procedure.outputItemTypeCode);
  if (procedure.outputMetadataDto case final type?) {
    return 'encodeRpcOutputJsonWithLuthor<$typeCode>(output: $variable, method: \'${_escapeDartString(procedure.rpcMethod)}\', toJson: (output) => ${_jsonEncodeExpression(type, 'output')}, validateJson: (json) => $dtoValidators.validateJson(\'${dtoComponentName(type)}\', json))';
  }
  if (procedure.outputUsesLuthor) {
    return 'encodeRpcOutputJsonWithLuthor<$typeCode>(output: $variable, method: \'${_escapeDartString(procedure.rpcMethod)}\', toJson: (output) => output.toJson(), validateJson: \$${procedure.outputTypeName}Schema.validate)';
  }
  return '$variable.toJson()';
}

/// [invocation] of the controller method, run inside the procedure's
/// interceptors when it has any. [input] is the variable holding its input.
String _interceptedInvocation(
  _ResolvedProcedure procedure,
  String invocation, {
  required String? input,
}) {
  if (procedure.interceptorBindings.isEmpty) return invocation;
  final interceptors = [
    for (final binding in procedure.interceptorBindings)
      'container.${binding.variableName}',
  ].join(', ');
  final (function, output) = procedure.isStream
      ? ('runProcedureStreamInterceptors', procedure.outputTypeCode)
      : (
          'runProcedureInterceptors',
          procedure.isVoid ? 'void' : procedure.outputTypeCode,
        );
  return '$function<$output>([$interceptors], rpcContext: context, '
      "procedure: metadataRegistry['${_escapeDartString(procedure.rpcMethod)}']!, "
      '${input == null ? '' : 'input: $input, '}'
      'handler: (context) => $invocation)';
}

String _serverHandlerExpression(
  _ResolvedProcedure procedure,
  String invocationExpression,
) {
  if (!procedure.isVoid) {
    return '(context, input) => $invocationExpression';
  }
  final invocation = procedure.handlerReturnsFuture
      ? 'await $invocationExpression;'
      : '$invocationExpression;';
  final asyncModifier = procedure.handlerReturnsFuture ? 'async ' : '';
  return '(context, input) $asyncModifier{ $invocation return null; }';
}

String? _restParameterDeclaration(
  _ResolvedInvocationParameter parameter,
  _ResolvedProcedure procedure, {
  required String dtoValidators,
}) {
  final routeLabel = _restRouteLabel(procedure);
  return switch (parameter.source) {
    _InvocationParameterSourceKind.context => null,
    _InvocationParameterSourceKind.rpcInput => null,
    _InvocationParameterSourceKind.path ||
    _InvocationParameterSourceKind.query ||
    _InvocationParameterSourceKind.header =>
      'final ${parameter.parameterName} = ${_restValueDecode(parameter.restValue!, source: parameter.source, wireName: parameter.wireName!, route: routeLabel, asJson: false)};',
    _InvocationParameterSourceKind.body =>
      'final ${parameter.parameterName} = decodeRestBody<${parameter.typeCode}>(rawBody: request.body, route: \'${_escapeDartString(routeLabel)}\', parameterName: \'${_escapeDartString(parameter.parameterName)}\', decode: ${_decodeRestBodyExpression(parameter, procedure, dtoValidators: dtoValidators)});',
  };
}

String _restInvocationArgumentExpression(
  _ResolvedInvocationParameter parameter,
) {
  return parameter.source == _InvocationParameterSourceKind.context
      ? 'context'
      : parameter.parameterName;
}

String _decodeRestBodyExpression(
  _ResolvedInvocationParameter parameter,
  _ResolvedProcedure procedure, {
  required String dtoValidators,
}) {
  final routeLabel = _restRouteLabel(procedure);
  final bodyContext = '$routeLabel body';
  if (parameter.metadataDto case final type?) {
    return '(rawBody) => ${_metadataDtoDecode(type, input: 'rawBody', label: bodyContext, dtoValidators: dtoValidators)}';
  }
  final nonNullableTypeCode = _nonNullableTypeCode(parameter.typeCode);
  if (_usesJsonObjectBodyDecode(nonNullableTypeCode)) {
    return "(rawBody) => expectJsonObject(rawBody, context: '${_escapeDartString(bodyContext)}')";
  }
  if (_isSupportedRestScalarType(parameter.typeCode)) {
    return "(rawBody) => decodeRestJsonValue<${parameter.typeCode}>(rawValue: rawBody, source: 'body parameter', name: '${_escapeDartString(parameter.parameterName)}', issuePath: const [], route: '${_escapeDartString(routeLabel)}')";
  }
  if (parameter.usesLuthor) {
    return "(rawBody) => decodeRpcInputWithLuthor<${parameter.typeCode}>(rawInput: rawBody, method: '${_escapeDartString(bodyContext)}', validate: \$${parameter.typeName!}Validate)";
  }
  return "(rawBody) => ${parameter.typeName!}.fromJson(Map<String, dynamic>.from(expectJsonObject(rawBody, context: '${_escapeDartString(bodyContext)}')))";
}

String _restRouteLabel(_ResolvedProcedure procedure) {
  return '${procedure.path!.method} ${procedure.path!.path}';
}

List<String> _restRpcInputDeclarations(
  _ResolvedRestRpcInput restRpcInput,
  _ResolvedProcedure procedure, {
  required String dtoValidators,
}) {
  final routeLabel = _restRouteLabel(procedure);
  final lines = <String>[];
  if (restRpcInput.mode == _ResolvedRestRpcInputMode.query) {
    lines.add('final rawInput = <String, Object?>{};');
  } else if (restRpcInput.bodyFields.isNotEmpty || restRpcInput.wholeBody) {
    lines.add(
      "final rawInput = decodeRestRpcInputBody(request, route: '${_escapeDartString(routeLabel)}', parameterName: '${_escapeDartString(restRpcInput.parameterName)}');",
    );
  } else {
    lines.add('final rawInput = <String, Object?>{};');
  }
  _appendRestRpcInputAssignments(lines, restRpcInput, routeLabel);
  lines.add(
    'final ${restRpcInput.parameterName} = (${_decodeInputExpression(procedure, dtoValidators: dtoValidators)})(rawInput);',
  );
  return lines;
}

void _appendRestRpcInputAssignments(
  List<String> lines,
  _ResolvedRestRpcInput restRpcInput,
  String routeLabel,
) {
  for (final (source, fields) in [
    (_InvocationParameterSourceKind.path, restRpcInput.pathFields),
    (_InvocationParameterSourceKind.query, restRpcInput.queryFields),
    (_InvocationParameterSourceKind.header, restRpcInput.headerFields),
  ]) {
    for (final field in fields) {
      // The DTO decodes and validates the JSON form, so issues name its key.
      final decode = _restValueDecode(
        field.value!,
        source: source,
        wireName: field.wireName,
        route: routeLabel,
        asJson: true,
        inputKey: field.jsonKey,
      );
      lines.add("rawInput['${_escapeDartString(field.name)}'] = $decode;");
    }
  }
}

/// The call that decodes the REST value named [wireName] from [source].
String _restValueDecode(
  _RestValue value, {
  required _InvocationParameterSourceKind source,
  required String wireName,
  required String route,
  required bool asJson,
  String? inputKey,
}) {
  final quotedName = "'${_escapeDartString(wireName)}'";
  final (raw, sourceLabel) = switch (source) {
    _InvocationParameterSourceKind.path => (
      'pathParameters[$quotedName]',
      'path parameter',
    ),
    _InvocationParameterSourceKind.query when value.isList => (
      'request.queryParametersAll[$quotedName]',
      'query parameter',
    ),
    _InvocationParameterSourceKind.query => (
      'lookupRestQueryParameter(request, $quotedName,'
          '${_inputKeyArgument(inputKey, wireName: wireName)}'
          " route: '${_escapeDartString(route)}')",
      'query parameter',
    ),
    _InvocationParameterSourceKind.header => (
      'lookupRestHeader(request.headers, $quotedName)',
      'header',
    ),
    _ => throw StateError('$source values are not REST text values'),
  };
  return value.decodeExpression(
    raw,
    asJson: asJson,
    source: sourceLabel,
    name: wireName,
    route: route,
    inputKey: inputKey,
  );
}

void _ensureUniqueWireNames(
  List<FormalParameterElement> parameters, {
  required String annotationLabel,
  required String Function(FormalParameterElement parameter) wireNameFor,
  required String methodName,
}) {
  final seenWireNames = <String>{};
  for (final parameter in parameters) {
    final wireName = wireNameFor(parameter);
    if (!seenWireNames.add(wireName)) {
      throw InvalidGenerationSourceError(
        'RPC method "$methodName" declares duplicate $annotationLabel wire name "$wireName".',
        element: parameter,
      );
    }
  }
}

void _validateRestPathBindings(
  RestRoutePattern route,
  List<FormalParameterElement> pathParameters, {
  required String methodName,
}) {
  final routeParameters = route.parameterNames.toSet();
  final boundParameters = pathParameters.map(_pathParamWireName).toSet();
  final unknownBindings = boundParameters.difference(routeParameters);
  if (unknownBindings.isNotEmpty) {
    throw InvalidGenerationSourceError(
      'RPC method "$methodName" declares @PathParam bindings not present in route "${route.path}": ${unknownBindings.join(', ')}.',
    );
  }
  final missingBindings = routeParameters.difference(boundParameters);
  if (missingBindings.isNotEmpty) {
    throw InvalidGenerationSourceError(
      'RPC method "$methodName" must declare @PathParam bindings for route "${route.path}": ${missingBindings.join(', ')}.',
    );
  }
}
