import 'package:dart_orpc_core/dart_orpc_core.dart';

/// The declarations under [key] that apply to the call, read with [parse].
///
/// One that [parse] rejects with an [ArgumentError] or a [FormatException]
/// fails the call with `INTERNAL_ERROR`, since it is a bug in the app.
List<R> readPolicyMetadata<R>(
  RpcGuardContext context,
  String key,
  R Function(JsonObject metadata) parse,
) {
  final declarations = <R>[];
  for (final metadata in context.procedure.metadataValues(key)) {
    try {
      declarations.add(parse(metadata));
    } on Object catch (error) {
      if (error is! ArgumentError && error is! FormatException) rethrow;
      throw RpcException(
        code: RpcErrorCode.internalError,
        message: 'Internal server error.',
        diagnostic:
            'Invalid "$key" metadata on '
            '"${context.procedure.rpcMethod}": ${_reason(error)}',
      );
    }
  }
  return declarations;
}

Object? _reason(Object error) => switch (error) {
  ArgumentError(:final message) => message,
  FormatException(:final message) => message,
  _ => error,
};
