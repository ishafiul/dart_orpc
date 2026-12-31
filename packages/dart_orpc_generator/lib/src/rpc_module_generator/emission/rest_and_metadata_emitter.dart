part of '../../rpc_module_generator.dart';

void _writeRestAndMetadataSections(
  StringBuffer buffer,
  _ModuleGenerationPlan context,
) {
  _writeRestRouteRegistries(buffer, context);
  _writeMetadataRegistries(buffer, context);
}

void _writeRestRouteRegistries(
  StringBuffer buffer,
  _ModuleGenerationPlan context,
) {
  final names = context.generatedNames;
  buffer
    ..writeln()
    ..writeln(
      'RestRouteRegistry ${names.createRestRouteRegistryFromContainerName}(${names.containerClassName} container) {',
    )
    ..writeln(
      _hasLocalRestRoutes(context)
          ? '  final metadataRegistry = ${names.metadataRegistryName};'
          : '',
    )
    ..writeln('  return RestRouteRegistry([');

  for (final controller in context.rootModule.allControllers) {
    for (final procedure in controller.procedures.where(
      (procedure) => procedure.path != null,
    )) {
      final routeClass = procedure.isStream
          ? 'RestStreamRoute'
          : 'RestUnaryRoute';
      buffer
        ..writeln(
          procedure.restRpcInput == null
              ? '    $routeClass('
              // The guards see the input too, so it is decoded before them.
              : '    $routeClass.withInput<${procedure.inputTypeCode!}>(',
        )
        ..writeln("      method: '${procedure.path!.method}',");
      buffer
        ..writeln("      path: '${_escapeDartString(procedure.path!.path)}',");
      final restRpcInput = procedure.restRpcInput;
      if (restRpcInput != null) {
        buffer.writeln('      decodeInput: (request, pathParameters) {');
        for (final declaration in _restRpcInputDeclarations(
          restRpcInput,
          procedure,
          dtoValidators: names.dtoValidatorsName,
        )) {
          buffer.writeln('        $declaration');
        }
        buffer
          ..writeln('        return ${restRpcInput.parameterName};')
          ..writeln('      },');
      }
      final inputParameter = restRpcInput == null
          ? ''
          : ', ${restRpcInput.parameterName}';
      buffer..writeln(
        '      handler: (context, request, pathParameters$inputParameter) ${procedure.isStream || !procedure.handlerReturnsFuture ? '{' : 'async {'}',
      );
      for (final parameter in procedure.restInvocationParameters) {
        if (parameter.source != _InvocationParameterSourceKind.rpcInput) {
          final declaration = _restParameterDeclaration(
            parameter,
            procedure,
            dtoValidators: names.dtoValidatorsName,
          );
          if (declaration != null) {
            buffer.writeln('        $declaration');
          }
        }
      }
      final invocationArguments = procedure.restInvocationParameters
          .map(_restInvocationArgumentExpression)
          .join(', ');
      final invocation = _interceptedInvocation(
        procedure,
        'container.${controller.instanceName}.${procedure.methodName}($invocationArguments)',
        input: procedure.restInvocationParameters
            .where(
              (parameter) =>
                  parameter.source == _InvocationParameterSourceKind.rpcInput,
            )
            .firstOrNull
            ?.parameterName,
      );
      final awaitPrefix = procedure.handlerReturnsFuture ? 'await ' : '';
      if (procedure.isStream) {
        buffer
          ..writeln('        final output = $invocation;')
          ..writeln(
            '        return output.map(${_encodeOutputExpression(procedure, dtoValidators: names.dtoValidatorsName)});',
          );
      } else if (procedure.isVoid) {
        buffer
          ..writeln('        $awaitPrefix$invocation;')
          ..writeln('        return null;');
      } else {
        buffer
          ..writeln('        final output = $awaitPrefix$invocation;')
          ..writeln(
            '        return ${_encodedOutput(procedure, 'output', dtoValidators: names.dtoValidatorsName)};',
          );
      }
      buffer
        ..writeln('      },')
        ..writeln(_restConstructorGuardBlock(procedure))
        ..writeln('    ),');
    }
  }

  buffer
    ..writeln('  ]);')
    ..writeln('}')
    ..writeln()
    ..writeln(
      '/// Builds the providers and returns the REST routes; nothing disposes',
    )
    ..writeln(
      '/// the providers. Use `buildRpcApp`, whose `close` does, to manage them.',
    )
    ..writeln(
      'Future<RestRouteRegistry> ${names.createRestRouteRegistryName}(${_containerParameterDeclaration(context)}) async =>',
    )
    ..writeln(
      '    ${names.createRestRouteRegistryFromContainerName}(await ${names.createContainerName}(${_containerArgumentList(context)}));',
    )
    ..writeln()
    ..writeln(
      'Future<RestRouteRegistry> ${names.composeRestRouteRegistryName}(${_containerParameterDeclaration(context)}) => ${names.createRestRouteRegistryName}(${_containerArgumentList(context)});',
    );
}

void _writeMetadataRegistries(
  StringBuffer buffer,
  _ModuleGenerationPlan context,
) {
  final names = context.generatedNames;
  buffer
    ..writeln()
    ..writeln(
      'final ProcedureMetadataRegistry ${names.metadataRegistryName} = ProcedureMetadataRegistry([',
    );
  for (final controller in context.rootModule.allControllers) {
    for (final procedure in controller.procedures) {
      _writeProcedureMetadata(buffer, procedure);
    }
  }
  buffer
    ..writeln(']);')
    ..writeln()
    ..writeln(
      'ProcedureMetadataRegistry ${names.createMetadataRegistryName}() => ${names.metadataRegistryName};',
    )
    ..writeln()
    ..writeln(
      'ProcedureMetadataRegistry ${names.composeMetadataRegistryName}() => ${names.createMetadataRegistryName}();',
    );
}

void _writeProcedureMetadata(
  StringBuffer buffer,
  _ResolvedProcedure procedure,
) {
  buffer
    ..writeln('    const ProcedureMetadata(')
    ..writeln("      rpcMethod: '${_escapeDartString(procedure.rpcMethod)}',")
    ..writeln(
      "      controllerNamespace: '${_escapeDartString(procedure.controllerNamespace)}',",
    )
    ..writeln(
      "      methodName: '${_escapeDartString(procedure.methodName)}',",
    );
  if (procedure.kindName != 'unary') {
    buffer.writeln('      kind: RpcProcedureKind.${procedure.kindName},');
  }
  if (procedure.resumeCursorKey case final cursorKey?) {
    buffer.writeln("      resumeCursorKey: '$cursorKey',");
  }
  if (procedure.path != null) {
    buffer.writeln(
      "      path: RestProcedureMetadata(method: '${procedure.path!.method}', path: '${_escapeDartString(procedure.path!.path)}'${procedure.path!.isSse ? ', responseKind: RestResponseKind.sse' : ''}${procedure.path!.statusCode == null ? '' : ', statusCode: ${procedure.path!.statusCode}'}${procedure.path!.headers.isEmpty ? '' : ', headers: ${_metadataValueExpression(procedure.path!.headers)}'}),",
    );
  }
  if (procedure.inputTypeCode != null) {
    buffer.writeln(
      "      inputTypeCode: '${_escapeDartString(procedure.inputTypeCode!)}',",
    );
  }
  buffer.writeln(
    "      outputTypeCode: '${_escapeDartString(procedure.metadataOutputTypeCode)}',",
  );
  if (procedure.summary case final summary?) {
    buffer.writeln("      summary: '${_escapeDartString(summary)}',");
  }
  if (procedure.description != null) {
    buffer.writeln(
      "      description: '${_escapeDartString(procedure.description!)}',",
    );
  }
  if (procedure.deprecation case final deprecation?) {
    buffer.writeln("      deprecation: '${_escapeDartString(deprecation)}',");
  }
  if (procedure.examples.isNotEmpty) {
    buffer.writeln('      examples: [');
    for (final example in procedure.examples) {
      final arguments = [
        "'${_escapeDartString(example.name)}'",
        if (example.summary case final summary?)
          "summary: '${_escapeDartString(summary)}'",
        if (example.input case final input?)
          'input: ${_metadataValueExpression(input)}',
        if (example.output case final output?)
          'output: ${_metadataValueExpression(output)}',
      ];
      buffer.writeln(
        '        ProcedureExampleMetadata(${arguments.join(', ')}),',
      );
    }
    buffer.writeln('      ],');
  }
  if (procedure.tags.isNotEmpty) {
    buffer..writeln('      tags: [');
    for (final tag in procedure.tags) {
      buffer.writeln("        '${_escapeDartString(tag)}',");
    }
    buffer.writeln('      ],');
  }
  if (procedure.guardTypeNames.isNotEmpty) {
    buffer..writeln('      guardTypes: [');
    for (final guardType in procedure.guardTypeNames) {
      buffer.writeln("        '${_escapeDartString(guardType)}',");
    }
    buffer.writeln('      ],');
  }
  final security = [
    if (procedure.bearerAuth case final bearer?)
      "ProcedureSecurityRequirement('bearerAuth'"
          "${bearer.required ? '' : ', optional: true'})",
    if (procedure.apiKeyAuth case final apiKey?)
      "ProcedureSecurityRequirement.apiKey('${apiKey.scheme}', "
          "header: '${apiKey.header}'"
          "${apiKey.required ? '' : ', optional: true'})",
  ];
  if (security.isNotEmpty) {
    buffer.writeln('      securityRequirements: [${security.join(', ')}],');
  }
  if (procedure.errors.isNotEmpty) {
    buffer.writeln('      errors: [');
    for (final error in procedure.errors) {
      buffer.writeln('        ${_procedureErrorLiteral(error)},');
    }
    buffer.writeln('      ],');
  }
  if (procedure.customMetadata.isNotEmpty) {
    buffer..writeln('      customMetadata: [');
    for (final metadata in procedure.customMetadata) {
      buffer.writeln(
        "        ProcedureCustomMetadata(key: '${_escapeDartString(metadata.key)}', value: ${_metadataValueExpression(metadata.value)}),",
      );
    }
    buffer.writeln('      ],');
  }
  if (procedure.parameters.isNotEmpty) {
    buffer..writeln('      parameters: [');
    for (final parameter in procedure.parameters) {
      buffer
        ..writeln('        ProcedureParameterMetadata(')
        ..writeln(
          "          parameterName: '${_escapeDartString(parameter.parameterName)}',",
        )
        ..writeln(
          "          wireName: '${_escapeDartString(parameter.wireName)}',",
        )
        ..writeln(
          '          source: ProcedureParameterSourceKind.${parameter.source.name},',
        )
        ..writeln(
          "          typeCode: '${_escapeDartString(parameter.typeCode)}',",
        );
      if (parameter.restValue case final value?) {
        // A type code describes String, int, double and bool; enums,
        // date-times and lists need the value type.
        if (value.isList ||
            value.kind == _RestScalarKind.enumeration ||
            value.kind == _RestScalarKind.dateTime) {
          buffer.writeln(
            '          valueType: ${_dtoTypeLiteral(value.dtoType)},',
          );
        }
        if (value.format case final format?) {
          buffer.writeln('          format: DtoStringFormat.${format.name},');
        }
      }
      if (parameter.schema case final field?) {
        final typeRequired = !parameter.typeCode.trim().endsWith('?');
        // A path parameter is always required.
        if (parameter.source != ProcedureParameterSourceKind.path &&
            field.required != typeRequired) {
          buffer.writeln('          required: ${field.required},');
        }
        // The value's format is already written as `format`.
        final constraints = switch (field.constraints) {
          final constraints
              when constraints.format != null &&
                  constraints.format == parameter.restValue?.format =>
            constraints.withFormat(null),
          final constraints => constraints,
        };
        if (!constraints.isEmpty) {
          buffer.writeln(
            '          constraints: ${_dtoConstraintsLiteral(constraints)},',
          );
        }
        if (field.defaultValue case final value?) {
          buffer.writeln(
            '          defaultValue: ${_metadataValueExpression(value)},',
          );
        }
      }
      buffer.writeln('        ),');
    }
    buffer.writeln('      ],');
  }
  buffer.writeln('    ),');
}

bool _hasLocalRpcProcedures(_ModuleGenerationPlan context) {
  return context.rootModule.allControllers.any(
    (controller) => controller.rpcCompatibleProcedures.isNotEmpty,
  );
}

bool _hasLocalRestRoutes(_ModuleGenerationPlan context) {
  return context.rootModule.allControllers.any(
    (controller) =>
        controller.procedures.any((procedure) => procedure.path != null),
  );
}

String _rpcGuardInvocationBlock(_ResolvedProcedure procedure) {
  final buffer = StringBuffer();
  buffer.writeln(
    "      metadata: metadataRegistry['${_escapeDartString(procedure.rpcMethod)}']!,",
  );
  if (procedure.guardBindings.isNotEmpty) {
    buffer.writeln('      guards: [');
    for (final guardBinding in procedure.guardBindings) {
      buffer.writeln('        container.${guardBinding.variableName},');
    }
    buffer.writeln('      ],');
  }
  return buffer.toString();
}

String _restConstructorGuardBlock(_ResolvedProcedure procedure) {
  final buffer = StringBuffer();
  buffer.writeln(
    "      metadata: metadataRegistry['${_escapeDartString(procedure.rpcMethod)}']!,",
  );
  if (procedure.guardBindings.isNotEmpty) {
    buffer.writeln('      guards: [');
    for (final guardBinding in procedure.guardBindings) {
      buffer.writeln('        container.${guardBinding.variableName},');
    }
    buffer.writeln('      ],');
  }
  return buffer.toString();
}

String _metadataValueExpression(Object? value) {
  if (value == null) {
    return 'null';
  }
  if (value is String) {
    return "'${_escapeDartString(value)}'";
  }
  if (value is bool || value is num) {
    return '$value';
  }
  if (value is List) {
    return '[${value.map(_metadataValueExpression).join(', ')}]';
  }
  if (value is Map<String, Object?>) {
    final entries = value.entries
        .map(
          (entry) =>
              "'${_escapeDartString(entry.key)}': ${_metadataValueExpression(entry.value)}",
        )
        .join(', ');
    return '{$entries}';
  }

  throw StateError('Unsupported procedure custom metadata value: $value');
}

String _procedureErrorLiteral(_ResolvedProcedureError error) {
  final code = switch (error.builtInName) {
    final name? => 'RpcErrorCode.$name',
    null => "RpcErrorCode('${error.wireName}', ${error.statusCode})",
  };
  return [
    'ProcedureErrorMetadata($code',
    if (error.detailsElement case final details?)
      ", detailsTypeCode: '${_escapeDartString(details.displayName)}'",
    if (error.message case final message?)
      ", message: '${_escapeDartString(message)}'",
    ')',
  ].join();
}
