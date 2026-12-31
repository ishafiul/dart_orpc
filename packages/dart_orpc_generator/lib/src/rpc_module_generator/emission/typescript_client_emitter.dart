part of '../../rpc_module_generator.dart';

/// Emits the TypeScript client of [context]'s module: a class per
/// controller, a function that creates them all, and the types they use.
String _emitTypeScriptClient({
  required String source,
  required _ModuleGenerationPlan context,
}) {
  final rootModule = context.rootModule;
  final controllers = rootModule.rpcCompatibleControllers;
  final clientName = context.generatedNames.rootClientName;
  final types = TypeScriptTypes(
    _extractModuleDtoSchemas(
      _collectOpenApiSchemaComponents(rootModule.allControllers),
    ).schemas,
    reservedNames: {
      ...typeScriptRuntimeNames,
      clientName,
      for (final controller in controllers) controller.clientClassName,
    },
  );

  final clients = StringBuffer();
  for (final controller in controllers) {
    _writeTypeScriptControllerClient(clients, controller, types);
  }

  final buffer = StringBuffer()
    ..writeln('// GENERATED CODE - DO NOT MODIFY BY HAND')
    ..writeln('// Generated from $source by dart_orpc_generator.')
    ..writeln()
    ..writeln('/* eslint-disable */')
    ..writeln()
    ..writeln('export interface $clientName {');
  for (final controller in controllers) {
    buffer.writeln(
      '  readonly ${controller.clientGetterName}: ${controller.clientClassName};',
    );
  }
  buffer
    ..writeln('}')
    ..writeln()
    ..writeln('/** Creates a client for every procedure of the server. */')
    ..writeln(
      'export function createClient(options: RpcClientOptions): $clientName {',
    )
    ..writeln('  const rpc = new RpcTransport(options);')
    ..writeln('  return {');
  for (final controller in controllers) {
    buffer.writeln(
      '    ${controller.clientGetterName}: new ${controller.clientClassName}(rpc),',
    );
  }
  buffer
    ..writeln('  };')
    ..writeln('}')
    ..write(clients);
  for (final declaration in types.declarations) {
    buffer
      ..writeln()
      ..write(declaration);
  }
  buffer
    ..writeln()
    ..write(typeScriptRuntime);
  return buffer.toString();
}

void _writeTypeScriptControllerClient(
  StringBuffer buffer,
  _ControllerBinding controller,
  TypeScriptTypes types,
) {
  buffer
    ..writeln()
    ..writeln('export class ${controller.clientClassName} {')
    ..writeln('  readonly #rpc: RpcTransport;')
    ..writeln()
    ..writeln('  constructor(rpc: RpcTransport) {')
    ..writeln('    this.#rpc = rpc;')
    ..writeln('  }');
  for (final procedure in controller.rpcCompatibleProcedures) {
    buffer.writeln();
    if (procedure.takesInputStream) {
      buffer.writeln(
        '  // ${procedure.methodName}: streams its input, which needs '
        'WebSocket; this client has no such transport.',
      );
      continue;
    }
    _writeTypeScriptProcedure(buffer, procedure, types);
  }
  buffer.writeln('}');
}

void _writeTypeScriptProcedure(
  StringBuffer buffer,
  _ResolvedProcedure procedure,
  TypeScriptTypes types,
) {
  final input = _typeScriptInputType(procedure, types);
  final output = _typeScriptOutputType(procedure, types);
  final parameters = [
    if (input != null) 'input: $input',
    'options?: RpcCallOptions',
  ].join(', ');
  final returnType = procedure.isStream
      ? 'AsyncGenerator<$output, void, undefined>'
      : 'Promise<$output>';
  // A method called `constructor` would be the class's own.
  final name = procedure.methodName == 'constructor'
      ? "['constructor']"
      : procedure.methodName;
  buffer
    ..write(
      typeScriptDoc([
        ?procedure.summary,
        ?procedure.description,
        if (procedure.deprecation case final deprecation?)
          '@deprecated $deprecation',
        for (final error in procedure.errors)
          '@throws {RpcError} `${error.wireName}`'
              '${switch (error.detailsElement) {
                final details? => ' with `details` of type `${types.reference(details.displayName)}`',
                null => '',
              }}.',
      ], indent: '  '),
    )
    ..writeln('  $name($parameters): $returnType {')
    ..writeln('    return this.#rpc.${procedure.isStream ? 'stream' : 'call'}(')
    ..writeln('      ${jsonEncode(procedure.rpcMethod)},')
    ..writeln('      ${input == null ? 'undefined' : 'input'},')
    ..writeln('      options,')
    ..writeln('    ) as $returnType;')
    ..writeln('  }');
}

String? _typeScriptInputType(
  _ResolvedProcedure procedure,
  TypeScriptTypes types,
) {
  if (!procedure.hasInput) return null;
  final name = switch (procedure.inputMetadataDto) {
    final type? => dtoComponentName(type),
    null => procedure.inputTypeElement!.displayName,
  };
  final nullable = procedure.inputTypeCode!.endsWith('?') ? ' | null' : '';
  return '${types.reference(name)}$nullable';
}

String _typeScriptOutputType(
  _ResolvedProcedure procedure,
  TypeScriptTypes types,
) {
  if (procedure.isVoid) return 'void';
  final typeCode = procedure.outputItemTypeCode;
  final name = procedure.outputCodecKind == _OutputCodecKind.jsonValue
      ? switch (typeCode.replaceFirst('?', '')) {
          'Null' => 'null',
          'String' => 'string',
          'bool' => 'boolean',
          _ => 'number',
        }
      : types.reference(switch (procedure.outputMetadataDto) {
          final type? => dtoComponentName(type),
          null => procedure.outputTypeElement!.displayName,
        });
  String orNull(String type, {required String typeCode}) =>
      typeCode.endsWith('?') ? '$type | null' : type;
  final value = orNull(name, typeCode: typeCode);
  if (!procedure.outputIsList) return value;
  return orNull('Array<$value>', typeCode: procedure.outputTypeCode);
}
