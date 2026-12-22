part of '../../rpc_module_generator.dart';

void _writeContainerAndProcedureSections(
  StringBuffer buffer,
  _ModuleGenerationPlan context,
) {
  _writeOverridesClass(buffer, context);
  _writeContainerClass(buffer, context);
  _writeContainerFactory(buffer, context);
  _writeLocalProcedureRegistry(buffer, context);
  _writeProcedureRegistry(buffer, context);
  _writeModuleRuntime(buffer, context);
}

/// The typed provider replacements `buildRpcApp(overrides:)` takes, one
/// optional field per provider the container builds.
void _writeOverridesClass(StringBuffer buffer, _ModuleGenerationPlan context) {
  final providers = context.providerInstantiations;
  if (providers.isEmpty) return;
  final name = context.generatedNames.overridesClassName;
  buffer
    ..writeln('/// Replacements for the providers of an app built from')
    ..writeln('/// [${context.moduleName}], for tests.')
    ..writeln('///')
    ..writeln(
      '/// Each field that is set replaces that provider for everything',
    )
    ..writeln('/// that depends on it. The app does not build, initialize or')
    ..writeln('/// dispose a replacement: whoever passes it owns it.')
    ..writeln('final class $name {')
    ..writeln('  const $name({')
    ..writeAll([
      for (final provider in providers) '    this.${provider.variableName},\n',
    ])
    ..writeln('  });')
    ..writeln();
  for (final provider in providers) {
    buffer.writeln('  final ${provider.typeName}? ${provider.variableName};');
  }
  buffer
    ..writeln('}')
    ..writeln();
}

void _writeContainerClass(StringBuffer buffer, _ModuleGenerationPlan context) {
  final names = context.generatedNames;
  final members = context.containerMembers;
  if (members.isEmpty) {
    buffer.writeln('class ${names.containerClassName} {');
    buffer.writeln('  ${names.containerClassName}(this._scope);');
  } else {
    buffer
      ..writeln('class ${names.containerClassName} {')
      ..writeln('  ${names.containerClassName}(this._scope, {')
      ..writeAll([
        for (final member in members) '    required this.${member.name},\n',
      ])
      ..writeln('  });');
  }
  buffer
    ..writeln()
    ..writeln('  final RpcProviderScope _scope;');
  for (final member in members) {
    buffer
      ..writeln()
      ..writeln('  final ${member.typeName} ${member.name};');
  }
  buffer
    ..writeln()
    ..writeln(
      '  /// Disposes what the container built, in reverse build order.',
    )
    ..writeln('  Future<void> dispose() => _scope.dispose();')
    ..writeln('}');
}

/// Builds every provider, then every controller, in dependency order. Each
/// is owned by the scope, which runs `onInit` before the next is built and
/// disposes what was built if anything fails.
void _writeContainerFactory(
  StringBuffer buffer,
  _ModuleGenerationPlan context,
) {
  final names = context.generatedNames;
  final hasOverrides = context.providerInstantiations.isNotEmpty;
  buffer
    ..writeln()
    ..writeln(
      'Future<${names.containerClassName}> ${names.createContainerName}(${_containerParameterDeclaration(context)}) =>',
    )
    ..writeln('    RpcProviderScope.build((scope) async {');
  for (final provider in context.providerInstantiations) {
    final created = provider.isAsync
        ? 'await ${provider.creationExpression}'
        : provider.creationExpression;
    final owned = 'await scope.own($created)';
    buffer.writeln(
      hasOverrides
          ? '  final ${provider.variableName} = overrides.${provider.variableName} ?? $owned;'
          : '  final ${provider.variableName} = $owned;',
    );
  }
  for (final controller in context.rootModule.allControllers) {
    buffer.writeln(
      '  final ${controller.instanceName} = await scope.own(${controller.creationExpression});',
    );
  }
  final members = context.containerMembers;
  buffer.writeln(
    members.isEmpty
        ? '  return ${names.containerClassName}(scope);'
        : '  return ${names.containerClassName}(scope, ${[for (final member in members) '${member.name}: ${member.name}'].join(', ')},);',
  );
  buffer.writeln('});');
}

void _writeLocalProcedureRegistry(
  StringBuffer buffer,
  _ModuleGenerationPlan context,
) {
  final names = context.generatedNames;
  buffer
    ..writeln()
    ..writeln(
      'RpcProcedureRegistry ${names.createRegistryFromContainerName}(${names.containerClassName} container) {',
    )
    ..writeln(
      _hasLocalRpcProcedures(context)
          ? '  final metadataRegistry = ${names.metadataRegistryName};'
          : '',
    )
    ..writeln('  return RpcProcedureRegistry([');

  for (final controller in context.rootModule.allControllers) {
    for (final procedure in controller.rpcCompatibleProcedures) {
      final inputTypeCode = procedure.inputTypeCode ?? 'Null';
      final procedureClass = switch (procedure.kindName) {
        'serverStream' => 'RpcStreamProcedure',
        'clientStream' => 'RpcClientStreamProcedure',
        'bidiStream' => 'RpcBidiStreamProcedure',
        _ => 'RpcUnaryProcedure',
      };
      final invocationExpression = _interceptedInvocation(
        procedure,
        'container.${controller.instanceName}.${procedure.methodName}(${procedure.serverInvocationArguments})',
        // A stream of inputs is the handler's to read.
        input: procedure.hasInput && !procedure.takesInputStream
            ? 'input'
            : null,
      );
      buffer
        ..writeln(
          '    $procedureClass<$inputTypeCode, ${procedure.outputTypeCode}>(',
        )
        ..writeln("      method: '${_escapeDartString(procedure.rpcMethod)}',")
        ..writeln(
          '      decodeInput: ${_decodeInputExpression(procedure, dtoValidators: names.dtoValidatorsName)},',
        )
        ..writeln(
          '      encodeOutput: ${_encodeOutputExpression(procedure, dtoValidators: names.dtoValidatorsName)},',
        )
        ..writeln(_rpcGuardInvocationBlock(procedure))
        ..writeln(
          '      handler: ${_serverHandlerExpression(procedure, invocationExpression)},',
        )
        ..writeln('    ),');
    }
  }

  buffer
    ..writeln('  ]);')
    ..writeln('}');
}

void _writeProcedureRegistry(
  StringBuffer buffer,
  _ModuleGenerationPlan context,
) {
  final names = context.generatedNames;
  final parameters = _containerParameterDeclaration(context);
  final arguments = _containerArgumentList(context);
  buffer
    ..writeln()
    ..writeln(
      '/// Builds the providers and returns the procedures; nothing disposes',
    )
    ..writeln(
      '/// the providers. Use `buildRpcApp`, whose `close` does, to manage them.',
    )
    ..writeln(
      'Future<RpcProcedureRegistry> ${names.createRegistryName}($parameters) async =>',
    )
    ..writeln(
      '    ${names.createRegistryFromContainerName}(await ${names.createContainerName}($arguments));',
    )
    ..writeln()
    ..writeln(
      'Future<RpcProcedureRegistry> ${names.composeProcedureRegistryName}($parameters) => ${names.createRegistryName}($arguments);',
    );
}

void _writeModuleRuntime(StringBuffer buffer, _ModuleGenerationPlan context) {
  final names = context.generatedNames;
  final parameters = _containerParameterDeclaration(context);
  final arguments = _containerArgumentList(context);
  const runtimeType =
      'Future<({RpcProcedureRegistry procedures, RestRouteRegistry restRoutes, Future<void> Function() dispose})>';

  buffer
    ..writeln()
    ..writeln('$runtimeType ${names.createRuntimeName}($parameters) async {')
    ..writeln(
      '  final container = await ${names.createContainerName}($arguments);',
    )
    ..writeln('  return (')
    ..writeln(
      '    procedures: ${names.createRegistryFromContainerName}(container),',
    )
    ..writeln(
      '    restRoutes: ${names.createRestRouteRegistryFromContainerName}(container),',
    )
    ..writeln('    dispose: container.dispose,')
    ..writeln('  );')
    ..writeln('}')
    ..writeln()
    ..writeln(
      '$runtimeType ${names.composeRuntimeName}($parameters) => ${names.createRuntimeName}($arguments);',
    );
}

/// `{…}` for a function that builds the container: the module's external
/// dependencies and its provider overrides, or nothing.
String _containerParameterDeclaration(_ModuleGenerationPlan context) {
  final fields = _containerParameterFields(context);
  return fields.isEmpty ? '' : '{$fields}';
}

String _containerParameterFields(_ModuleGenerationPlan context) => [
  if (_dependencyParameterFields(context) case final dependencies
      when dependencies.isNotEmpty)
    dependencies,
  if (context.providerInstantiations.isNotEmpty)
    '${context.generatedNames.overridesClassName} overrides = const ${context.generatedNames.overridesClassName}()',
].join(', ');

String _containerArgumentList(_ModuleGenerationPlan context) => [
  if (_dependencyArgumentList(context) case final dependencies
      when dependencies.isNotEmpty)
    dependencies,
  if (context.providerInstantiations.isNotEmpty) 'overrides: overrides',
].join(', ');

String _dependencyParameterFields(_ModuleGenerationPlan context) {
  return context.externalProviderRequirements
      .map(
        (requirement) =>
            'required ${requirement.typeName} ${requirement.variableName}',
      )
      .join(', ');
}

String _dependencyArgumentList(_ModuleGenerationPlan context) {
  if (context.externalProviderRequirements.isEmpty) return '';
  return '${context.externalProviderRequirements.map((requirement) => '${requirement.variableName}: ${requirement.variableName}').join(', ')}';
}
