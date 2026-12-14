import 'json_utils.dart';
import 'rpc_error_code.dart';

/// The typed `details` of an application error.
///
/// A class annotated with `@RpcError` gets this interface from its generated
/// `_$<Name>RpcError` mixin; `RpcException.withDetails` turns an instance into
/// an exception with its [code], [defaultMessage] and [toJson] as details.
abstract interface class RpcErrorDetails {
  /// The error code these details belong to.
  RpcErrorCode get code;

  /// The message used when the exception is given none.
  String get defaultMessage;

  /// The details as sent in `error.details`.
  JsonObject toJson();
}
