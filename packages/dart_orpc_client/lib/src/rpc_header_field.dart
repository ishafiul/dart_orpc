import 'package:dart_orpc_core/dart_orpc_core.dart';

import 'rpc_call_options.dart';
import 'rpc_client_exception.dart';

/// An input field that the server reads from a request header, as generated
/// client methods pass it to the callers.
///
/// A transport with per-call headers sends it as [header]. Any other, such
/// as `WebSocketRpcTransport`, sends it as [field] of the input, where the
/// server looks when the header is absent.
final class RpcHeaderField {
  const RpcHeaderField(
    this.header, {
    required this.text,
    required this.field,
    required this.json,
  });

  /// The header's name.
  final String header;

  /// The header's value.
  final String text;

  /// The field's name in the input.
  final String field;

  /// The field's value in the input.
  final Object json;
}

/// [options] with [fields] as headers.
RpcCallOptions? withHeaderFields(
  RpcCallOptions? options,
  List<RpcHeaderField> fields,
) => fields.isEmpty
    ? options
    : RpcCallOptions(
        headers: {
          ...?options?.headers,
          for (final field in fields) field.header: field.text,
        },
        bearerToken: options?.bearerToken,
        timeout: options?.timeout,
        cancellation: options?.cancellation,
      );

/// [request] with [fields] in its input.
RpcRequest withInputFields(RpcRequest request, List<RpcHeaderField> fields) =>
    fields.isEmpty
    ? request
    : RpcRequest(
        method: request.method,
        input: <String, Object?>{
          ...?request.input as Map<String, Object?>?,
          for (final field in fields) field.field: field.json,
        },
      );

RpcClientConfigurationException unsupportedCallOptions(String method) =>
    RpcClientConfigurationException(
      'RPC method "$method" was called with per-call headers or a bearer '
      'token, which this transport does not support. Set them on the '
      'transport, or use HttpRpcTransport.',
    );
