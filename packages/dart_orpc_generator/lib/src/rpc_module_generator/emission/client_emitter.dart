part of '../../rpc_module_generator.dart';

void _writeClientSections(StringBuffer buffer, _ModuleGenerationPlan context) {
  _writeRootClient(buffer, context);
  _writeControllerClients(buffer, context);
  _writeGeneratedExtension(buffer, context);
}

void _writeRootClient(StringBuffer buffer, _ModuleGenerationPlan context) {
  final names = context.generatedNames;
  final usesTransports =
      context.hasImportedRpcClientControllers ||
      context.composedRpcClientGetters.isNotEmpty;
  buffer
    ..writeln()
    ..writeln('class ${names.rootClientName} {');
  if (!usesTransports) {
    // A module without client procedures keeps the same constructor, but
    // has nothing to call, so it stores no transports.
    buffer
      ..writeln(
        '  ${names.rootClientName}({required RpcClientTransports transports});',
      )
      ..writeln('}');
    return;
  }
  buffer
    ..writeln(
      '  ${names.rootClientName}({required RpcClientTransports transports}) : _transports = transports;',
    )
    ..writeln()
    ..writeln('  final RpcClientTransports _transports;')
    ..writeln();
  for (final importedModule in context.importedModulesWithRpcClients) {
    final importedRootClientName = _rootClientNameFor(
      importedModule.displayName,
      reservedNames: {
        for (final controller in importedModule.rpcCompatibleControllers)
          controller.clientClassName,
      },
    );
    final importedClientFieldName =
        '_${_camelCase(importedModule.displayName)}Client';
    buffer.writeln(
      '  late final $importedRootClientName $importedClientFieldName = $importedRootClientName(transports: _transports);',
    );
  }
  for (final getter in context.composedRpcClientGetters) {
    buffer.writeln(
      '  late final ${getter.clientGetterName} = ${getter.initializerExpression};',
    );
  }
  buffer.writeln('}');
}

void _writeControllerClients(
  StringBuffer buffer,
  _ModuleGenerationPlan context,
) {
  for (final controller in context.rpcClientControllers) {
    for (final procedure in controller.rpcCompatibleProcedures) {
      _writeClientRequestOptions(buffer, procedure);
    }
    buffer
      ..writeln()
      ..writeln('class ${controller.clientClassName} {')
      ..writeln('  ${controller.clientClassName}(this._transports);')
      ..writeln()
      ..writeln('  final RpcClientTransports _transports;');
    for (final procedure in controller.rpcCompatibleProcedures) {
      _writeClientProcedure(buffer, procedure);
    }
    buffer.writeln('}');
  }
}

void _writeClientRequestOptions(
  StringBuffer buffer,
  _ResolvedProcedure procedure,
) {
  final headerParameters = _clientHeaderParameters(procedure);
  if (headerParameters.isEmpty) return;
  final typeName = _clientRequestOptionsTypeName(procedure);
  buffer
    ..writeln()
    ..writeln('  /// Typed transport options for `${procedure.rpcMethod}`.')
    ..writeln('  final class $typeName {')
    ..writeln('    const $typeName({');
  for (final parameter in headerParameters) {
    buffer.writeln('      required this.${parameter.parameterName},');
  }
  buffer
    ..writeln('      this.call,')
    ..writeln('    });');
  for (final parameter in headerParameters) {
    buffer.writeln(
      '    final ${parameter.typeCode} ${parameter.parameterName};',
    );
  }
  buffer
    ..writeln('    final RpcCallOptions? call;')
    ..writeln('  }')
    ..writeln();
}

/// The blank line before a client method, and its `@Deprecated`.
void _writeClientMethodLead(StringBuffer buffer, _ResolvedProcedure procedure) {
  buffer.writeln();
  if (procedure.deprecation case final deprecation?) {
    buffer.writeln("  @Deprecated('${_escapeDartString(deprecation)}')");
  }
}

void _writeClientProcedure(StringBuffer buffer, _ResolvedProcedure procedure) {
  if (procedure.takesInputStream) {
    _writeInputStreamClientProcedure(buffer, procedure);
    return;
  }
  final headerFieldsLine = _clientHeaderFieldsLine(procedure);
  final decodeLine = '      decode: ${_clientDecodeExpression(procedure)},';
  final returnType = procedure.isStream ? 'Stream' : 'Future';
  final callerType = procedure.isStream ? 'RpcStreamCaller' : 'RpcCaller';
  final transportExpression = procedure.isStream
      ? "_transports.requireStreaming('${_escapeDartString(procedure.rpcMethod)}')"
      : "_transports.requireUnary('${_escapeDartString(procedure.rpcMethod)}')";
  final callerMethod = procedure.isStream ? 'call' : 'call';
  final headerParameters = _clientHeaderParameters(procedure);
  final hasCallOptions =
      procedure.acceptsCallOptions || headerParameters.isNotEmpty;
  final optionsDeclaration = headerParameters.isNotEmpty
      ? '{required ${_clientRequestOptionsTypeName(procedure)} requestOptions}'
      : hasCallOptions
      ? '{RpcCallOptions? options}'
      : '';
  final optionsExpression = headerParameters.isNotEmpty
      ? 'requestOptions.call'
      : hasCallOptions
      ? 'options'
      : 'null';
  final inputExpression = procedure.hasInput && headerParameters.isNotEmpty
      ? _clientInputExpression(procedure, procedure.inputParameterName!)
      : procedure.hasInput
      ? '${procedure.inputParameterName!}.toJson()'
      : null;
  if (procedure.isVoid) {
    _writeVoidClientProcedure(
      buffer,
      procedure,
      transportExpression: transportExpression,
    );
    return;
  }
  if (procedure.hasInput) {
    _writeClientMethodLead(buffer, procedure);
    buffer
      ..writeln(
        '  $returnType<${procedure.outputTypeCode}> ${procedure.methodName}(${procedure.inputTypeCode!} ${procedure.inputParameterName!}${optionsDeclaration.isEmpty ? '' : ', $optionsDeclaration'}) {',
      )
      ..writeln(
        '    return $callerType($transportExpression).$callerMethod<${procedure.outputTypeCode}>(',
      )
      ..writeln("      method: '${_escapeDartString(procedure.rpcMethod)}',")
      ..writeln('      input: $inputExpression,')
      ..writeln('      options: $optionsExpression,')
      ..write(headerFieldsLine)
      ..writeln(decodeLine)
      ..writeln('    );')
      ..writeln('  }');
    return;
  }
  _writeClientMethodLead(buffer, procedure);
  buffer
    ..writeln(
      '  $returnType<${procedure.outputTypeCode}> ${procedure.methodName}(${optionsDeclaration.isEmpty ? '' : optionsDeclaration}) {',
    )
    ..writeln(
      '    return $callerType($transportExpression).$callerMethod<${procedure.outputTypeCode}>(',
    )
    ..writeln("      method: '${_escapeDartString(procedure.rpcMethod)}',")
    ..writeln('      options: $optionsExpression,')
    ..write(headerFieldsLine)
    ..writeln(decodeLine)
    ..writeln('    );')
    ..writeln('  }');
}

/// A client-stream or bidirectional method: it takes the inputs as a
/// stream and sends each with `toJson`. Only the cancellation of its
/// options applies, since WebSocket calls carry no per-call headers.
void _writeInputStreamClientProcedure(
  StringBuffer buffer,
  _ResolvedProcedure procedure,
) {
  final inputs = procedure.inputParameterName!;
  final returnType = procedure.isStream
      ? 'Stream<${procedure.outputTypeCode}>'
      : procedure.isVoid
      ? 'Future<void>'
      : 'Future<${procedure.outputTypeCode}>';
  final callerMethod = procedure.isStream ? 'bidiStream' : 'clientStream';
  final decode = procedure.isVoid
      ? '(_) => null'
      : _clientDecodeExpression(procedure);
  _writeClientMethodLead(buffer, procedure);
  buffer
    ..writeln(
      '  $returnType ${procedure.methodName}(Stream<${procedure.inputTypeCode!}> $inputs, {RpcCallOptions? options}) {',
    )
    ..writeln(
      "    return RpcInputStreamCaller(_transports.requireInputStreaming('${_escapeDartString(procedure.rpcMethod)}')).$callerMethod<${procedure.outputTypeCode}>(",
    )
    ..writeln("      method: '${_escapeDartString(procedure.rpcMethod)}',")
    ..writeln('      inputs: $inputs.map((input) => input.toJson()),')
    ..writeln('      options: options,')
    ..writeln('      decode: $decode,')
    ..writeln('    );')
    ..writeln('  }');
}

String _clientDecodeExpression(_ResolvedProcedure procedure) {
  if (!procedure.outputIsList) {
    return '(json) => ${_clientDecodedValue(procedure, 'json')}';
  }
  final context = 'RPC response for "${procedure.rpcMethod}"';
  final items =
      "[for (final item in expectJsonList(json, context: '${_escapeDartString(context)}')) "
      '${_clientDecodedValue(procedure, 'item')}]';
  return '(json) => ${_unlessNull('json', items, typeCode: procedure.outputTypeCode)}';
}

/// The expression that decodes [json], the output or an item of a list.
String _clientDecodedValue(_ResolvedProcedure procedure, String json) {
  final typeCode = _nonNullableTypeCode(procedure.outputItemTypeCode);
  final context = 'RPC response for "${procedure.rpcMethod}"';
  final String decoded;
  if (procedure.outputCodecKind == _OutputCodecKind.jsonValue) {
    decoded = switch (typeCode) {
      'double' => '($json as num).toDouble()',
      'Null' => 'null',
      _ => '$json as $typeCode',
    };
  } else if (procedure.outputMetadataDto case final type?) {
    decoded = _jsonDecodeExpression(type, json, context: context);
  } else {
    decoded =
        '$typeCode.fromJson(Map<String, dynamic>.from('
        "expectJsonObject($json, context: '${_escapeDartString(context)}')))";
  }
  return _unlessNull(json, decoded, typeCode: procedure.outputItemTypeCode);
}

void _writeVoidClientProcedure(
  StringBuffer buffer,
  _ResolvedProcedure procedure, {
  required String transportExpression,
}) {
  final headerFieldsLine = _clientHeaderFieldsLine(procedure);
  final headerParameters = _clientHeaderParameters(procedure);
  final optionsDeclaration = headerParameters.isNotEmpty
      ? '{required ${_clientRequestOptionsTypeName(procedure)} requestOptions}'
      : procedure.acceptsCallOptions
      ? '{RpcCallOptions? options}'
      : '';
  final inputExpression = procedure.hasInput && headerParameters.isNotEmpty
      ? _clientInputExpression(procedure, procedure.inputParameterName!)
      : procedure.hasInput
      ? '${procedure.inputParameterName!}.toJson()'
      : null;
  final parameters = [
    if (procedure.hasInput)
      '${procedure.inputTypeCode!} ${procedure.inputParameterName!}',
    if (optionsDeclaration.isNotEmpty) optionsDeclaration,
  ].join(', ');
  final optionsExpression = headerParameters.isNotEmpty
      ? 'requestOptions.call'
      : procedure.acceptsCallOptions
      ? 'options'
      : 'null';
  _writeClientMethodLead(buffer, procedure);
  buffer
    ..writeln('  Future<void> ${procedure.methodName}($parameters) async {')
    ..writeln('    await RpcCaller($transportExpression).call<Null>(')
    ..writeln("      method: '${_escapeDartString(procedure.rpcMethod)}',");
  if (procedure.hasInput) {
    buffer.writeln('      input: $inputExpression,');
  }
  buffer
    ..writeln('      options: $optionsExpression,')
    ..write(headerFieldsLine)
    ..writeln('      decode: (_) => null,')
    ..writeln('    );')
    ..writeln('  }');
}

List<_ResolvedParameter> _clientHeaderParameters(_ResolvedProcedure procedure) {
  return procedure.parameters
      .where(
        (parameter) =>
            parameter.source == ProcedureParameterSourceKind.header &&
            !parameter.typeCode.endsWith('?'),
      )
      .toList(growable: false);
}

String _clientRequestOptionsTypeName(_ResolvedProcedure procedure) {
  return '${_pascalCase(procedure.controllerNamespace)}${_pascalCase(procedure.methodName)}RequestOptions';
}

String _clientInputExpression(_ResolvedProcedure procedure, String inputName) {
  final fields = _clientHeaderParameters(procedure)
      .map((parameter) => "'${_escapeDartString(parameter.parameterName)}'")
      .join(', ');
  return '<String, Object?>{...$inputName.toJson()}..removeWhere((key, _) => [$fields].contains(key))';
}

/// The `headerFields` argument of a call: the header-bound fields of
/// [procedure] with their `requestOptions` values. Empty when it has none.
String _clientHeaderFieldsLine(_ResolvedProcedure procedure) {
  final fields = [
    for (final parameter in _clientHeaderParameters(procedure))
      _clientHeaderField(
        parameter,
        'requestOptions.${parameter.parameterName}',
      ),
  ];
  return fields.isEmpty ? '' : '      headerFields: [${fields.join(', ')}],\n';
}

String _clientHeaderField(_ResolvedParameter parameter, String value) {
  final text = _clientHeaderTextExpression(parameter, value);
  final json = switch (parameter.restValue?.kind) {
    _RestScalarKind.integer ||
    _RestScalarKind.number ||
    _RestScalarKind.boolean => value,
    _RestScalarKind.enumeration => _clientEnumJsonExpression(parameter, value),
    null || _RestScalarKind.string || _RestScalarKind.dateTime => text,
  };
  return "RpcHeaderField('${_escapeDartString(parameter.wireName)}', "
      "text: $text, field: '${_escapeDartString(parameter.parameterName)}', "
      'json: $json)';
}

/// The JSON value of the enum constant [value].
String _clientEnumJsonExpression(_ResolvedParameter parameter, String value) {
  final cases = [
    for (final (name, json) in parameter.restValue!.enumConstants)
      '${parameter.typeCode}.$name => '
          '${json is String ? "'${_escapeDartString(json)}'" : '$json'}',
  ];
  return 'switch ($value) {${cases.join(', ')}}';
}

/// The header text of [value], an expression of [parameter]'s type: what the
/// server's REST and RPC header decoding reads back.
String _clientHeaderTextExpression(_ResolvedParameter parameter, String value) {
  final restValue = parameter.restValue;
  return switch (restValue?.kind) {
    null || _RestScalarKind.string => value,
    _RestScalarKind.integer ||
    _RestScalarKind.number ||
    _RestScalarKind.boolean => '$value.toString()',
    _RestScalarKind.dateTime => '$value.toUtc().toIso8601String()',
    _RestScalarKind.enumeration =>
      'switch ($value) {${[for (final (name, jsonValue) in restValue!.enumConstants) "${parameter.typeCode}.$name => '${_escapeDartString('$jsonValue')}'"].join(', ')}}',
  };
}

void _writeGeneratedExtension(
  StringBuffer buffer,
  _ModuleGenerationPlan context,
) {
  final names = context.generatedNames;
  buffer
    ..writeln()
    ..writeln(
      'extension DartOrpc${context.moduleName}Generated on ${context.moduleName} {',
    )
    ..writeln(
      '  Future<RpcProcedureRegistry> procedureRegistry(${_containerParameterDeclaration(context)}) => ${names.composeProcedureRegistryName}(${_containerArgumentList(context)});',
    )
    ..writeln(
      '  Future<RestRouteRegistry> restRouteRegistry(${_containerParameterDeclaration(context)}) => ${names.composeRestRouteRegistryName}(${_containerArgumentList(context)});',
    )
    ..writeln(
      '  ProcedureMetadataRegistry procedureMetadata() => ${names.composeMetadataRegistryName}();',
    )
    ..writeln(
      '  DtoSchemaRegistry dtoSchemaRegistry() => ${names.composeDtoSchemaRegistryName}();',
    )
    ..writeln(
      '  JsonObject openApiDocument({OpenApiDocumentOptions? options}) => ${names.composeOpenApiDocumentName}(options: options);',
    )
    ..writeln(
      '  Future<RpcHttpApp> buildRpcApp(${_buildAppParameterBlock(context)}) => ${names.composeBuildAppName}(${_buildAppForwardedArguments(context)});',
    )
    ..writeln(
      '  ${names.rootClientName} createClient({required RpcClientTransports transports}) => ${names.rootClientName}(transports: transports);',
    )
    ..writeln('}');
}
