import 'dto_schema_metadata.dart';
import 'procedure_metadata.dart';
import 'rpc_context.dart';

/// What the app serving a call offers: the metadata of every procedure it
/// registers and the schemas of the DTOs those procedures take and return.
///
/// It is the build-time description the generator writes, the same one
/// OpenAPI and validation read, so code that describes procedures to someone
/// else, such as an LLM tool host or an MCP endpoint, offers exactly what the
/// app serves. The generated `buildRpcApp` binds it in every call's context;
/// read it with [RpcContextAppMetadata.appMetadata]:
///
/// ```dart
/// final metadata = context.appMetadata;
/// final schemas = JsonSchemaGenerator(metadata.dtoSchemas);
/// for (final procedure in metadata.procedures.procedures) {
///   final parameters = schemas.procedureInput(procedure);
///   // Offer procedure.rpcMethod with procedure.description and parameters.
/// }
/// ```
final class RpcAppMetadata {
  const RpcAppMetadata({required this.procedures, required this.dtoSchemas});

  /// The metadata of every procedure the app registers.
  final ProcedureMetadataRegistry procedures;

  /// The schemas of the DTOs the procedures take and return.
  final DtoSchemaRegistry dtoSchemas;
}

/// The [RpcAppMetadata] of the app serving a call. Generated apps bind it in
/// every call's context; read it through [RpcContextAppMetadata].
const rpcAppMetadataKey = RpcContextKey<RpcAppMetadata>(
  'dart_orpc.appMetadata',
);

/// Reads the [RpcAppMetadata] of the app serving this context's call.
extension RpcContextAppMetadata on RpcContext {
  /// The procedures and DTO schemas of the app serving this call.
  ///
  /// Throws a [StateError] when none is bound: apps built by the generated
  /// `buildRpcApp` bind one, and a context or `RpcHttpApp` built by hand
  /// needs [rpcAppMetadataKey] bound.
  RpcAppMetadata get appMetadata =>
      binding(rpcAppMetadataKey) ??
      (throw StateError(
        'This RpcContext has no RpcAppMetadata. Apps built by the generated '
        'buildRpcApp bind it; pass appMetadata to an RpcHttpApp built by '
        'hand, or bind rpcAppMetadataKey in a context built by hand.',
      ));
}
