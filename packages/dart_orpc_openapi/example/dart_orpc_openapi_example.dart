import 'dart:convert';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_openapi/dart_orpc_openapi.dart';

/// `dart_orpc_generator` writes this metadata from your controllers and DTOs,
/// and a generated app serves the document at `/openapi.json`.
void main() {
  final document = createOpenApiDocument(
    title: 'Todo API',
    version: '1.0.0',
    procedures: ProcedureMetadataRegistry([
      const ProcedureMetadata(
        rpcMethod: 'todo.count',
        controllerNamespace: 'todo',
        methodName: 'count',
        outputTypeCode: 'int',
        path: RestProcedureMetadata(method: 'GET', path: '/todos/count'),
      ),
    ]),
  );

  print(const JsonEncoder.withIndent('  ').convert(document));
}
