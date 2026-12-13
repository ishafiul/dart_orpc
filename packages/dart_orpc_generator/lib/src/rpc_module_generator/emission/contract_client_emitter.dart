part of '../../rpc_module_generator.dart';

/// Emits a client-only library for the contract package.
///
/// It reuses the client emitters of the `.orpc.dart` library, so both clients
/// are the same code, and adds the procedure names of each controller. It
/// emits no server wiring.
String _emitContractClientLibrary({
  required String source,
  required Set<String> imports,
  required Set<String> exports,
  required List<_ModuleGenerationPlan> plans,
}) {
  final buffer = StringBuffer()
    ..writeln('// GENERATED CODE - DO NOT MODIFY BY HAND')
    ..writeln('// Generated from $source by dart_orpc_generator.')
    ..writeln()
    ..writeln('// ignore_for_file: unnecessary_import')
    ..writeln();
  for (final exportDirective in exports.toList()..sort()) {
    buffer.writeln(exportDirective);
  }
  buffer.writeln();
  for (final importDirective in imports.toList()..sort()) {
    buffer.writeln(importDirective);
  }
  for (final plan in plans) {
    _writeRootClient(buffer, plan);
    _writeControllerClients(buffer, plan);
    _writeProcedureNames(buffer, plan);
  }
  return buffer.toString();
}

void _writeProcedureNames(StringBuffer buffer, _ModuleGenerationPlan context) {
  for (final controller in context.rpcClientControllers) {
    final procedures = controller.rpcCompatibleProcedures;
    final namespace = procedures.first.controllerNamespace;
    buffer
      ..writeln()
      ..writeln('/// RPC method names of the `$namespace` procedures.')
      ..writeln('abstract final class ${_pascalCase(namespace)}Procedures {');
    for (final procedure in procedures) {
      buffer.writeln(
        "  static const String ${procedure.methodName} = '${_escapeDartString(procedure.rpcMethod)}';",
      );
    }
    buffer.writeln('}');
  }
}
