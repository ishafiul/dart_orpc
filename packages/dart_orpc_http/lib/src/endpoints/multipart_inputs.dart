import 'package:dart_orpc_core/dart_orpc_core.dart';

/// Which procedures take a `multipart/form-data` body: those whose
/// `@RpcInput` holds an `RpcFile` ([DtoSchemaRegistry.holdsFiles]), the
/// inputs OpenAPI documents as multipart. Without [_schemas], as for a
/// handler built by hand, every REST `@RpcInput` body does, and RPC calls
/// are not checked.
final class MultipartInputs {
  MultipartInputs(this._schemas);

  final DtoSchemaRegistry? _schemas;
  final Map<String, bool> _byTypeCode = {};

  /// Whether the DTO schemas are known, so RPC calls can be checked.
  bool get knowsSchemas => _schemas != null;

  bool accepts(ProcedureMetadata metadata) {
    final typeCode = metadata.inputTypeCode;
    if (typeCode == null) return false;
    final schemas = _schemas;
    if (schemas == null) return true;
    return _byTypeCode[typeCode] ??= switch (schemas.forTypeCode(
      typeCode.endsWith('?')
          ? typeCode.substring(0, typeCode.length - 1)
          : typeCode,
    )) {
      final schema? => schemas.holdsFiles(schema),
      null => false,
    };
  }
}
