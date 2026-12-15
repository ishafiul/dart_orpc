/// What went wrong on the client side of an RPC call, as opposed to an
/// `RpcException` the server answered with.
enum RpcClientErrorKind {
  /// The request could not be sent, or the connection failed on the way.
  connection,

  /// The transport was closed by the app.
  closed,

  /// The request could not be encoded as JSON.
  encoding,

  /// The server's answer is not a valid RPC response: empty, not JSON, a
  /// malformed error code, or an HTTP error without an RPC error body.
  invalidResponse,

  /// The result did not decode into the expected type.
  decoding,

  /// The client is set up wrong, such as a missing transport for a call.
  configuration,

  /// Not classified; [RpcClientException]s made without a kind.
  unknown,
}

/// A client-side failure of an RPC call. [kind] says what failed; [cause]
/// is the underlying error and [statusCode] the HTTP status, when known.
class RpcClientException implements Exception {
  const RpcClientException(
    this.message, {
    this.kind = RpcClientErrorKind.unknown,
    this.cause,
    this.statusCode,
  });

  final String message;
  final RpcClientErrorKind kind;

  /// The error that caused this one, such as a `SocketException`.
  final Object? cause;

  /// The HTTP status of the response, when there was one.
  final int? statusCode;

  @override
  String toString() => 'RpcClientException: $message';
}

final class RpcClientConfigurationException extends RpcClientException {
  const RpcClientConfigurationException(super.message)
    : super(kind: RpcClientErrorKind.configuration);

  factory RpcClientConfigurationException.missingUnary(String method) {
    return RpcClientConfigurationException(
      'RPC method "$method" requires a unary transport.',
    );
  }

  factory RpcClientConfigurationException.missingStreaming(String method) {
    return RpcClientConfigurationException(
      'RPC method "$method" requires a streaming transport.',
    );
  }

  factory RpcClientConfigurationException.missingInputStreaming(
    String method,
  ) {
    return RpcClientConfigurationException(
      'RPC method "$method" streams its inputs, which needs a streaming '
      'transport that implements RpcInputStreamTransport, such as '
      'WebSocketRpcTransport.',
    );
  }

  @override
  String toString() => 'RpcClientConfigurationException: $message';
}
