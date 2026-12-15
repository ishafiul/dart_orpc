import 'package:dart_orpc_core/dart_orpc_core.dart';

import 'rpc_client_exception.dart';
import 'rpc_call_options.dart';

abstract interface class RpcUnaryTransport {
  Future<Object?> send(RpcRequest request);
}

abstract interface class RpcStreamTransport {
  Stream<Object?> subscribe(RpcRequest request);
}

abstract interface class RpcUnaryTransportWithOptions
    implements RpcUnaryTransport {
  Future<Object?> sendWithOptions(
    RpcRequest request, {
    RpcCallOptions? options,
  });
}

abstract interface class RpcStreamTransportWithOptions
    implements RpcStreamTransport {
  Stream<Object?> subscribeWithOptions(
    RpcRequest request, {
    RpcCallOptions? options,
  });
}

abstract interface class RpcDuplexTransport
    implements RpcUnaryTransport, RpcStreamTransport {}

/// A transport that streams inputs to the server, for client-stream and
/// bidirectional procedures.
///
/// Both methods start the call when the returned stream is listened to and
/// read [inputs] only as fast as the server asks for them. Cancelling the
/// subscription cancels the call and the subscription to [inputs].
abstract interface class RpcInputStreamTransport {
  /// Streams [inputs] to the client-stream procedure [method]. The returned
  /// stream emits the procedure's one result, then ends.
  Stream<Object?> clientStream(String method, Stream<Object?> inputs);

  /// Streams [inputs] to the bidirectional procedure [method] while the
  /// returned stream emits its outputs.
  Stream<Object?> bidiStream(String method, Stream<Object?> inputs);
}

final class RpcClientTransports {
  const RpcClientTransports.unary(RpcUnaryTransport transport)
    : unary = transport,
      streaming = null;

  const RpcClientTransports.streaming(RpcStreamTransport transport)
    : unary = null,
      streaming = transport;

  const RpcClientTransports.duplex(RpcDuplexTransport transport)
    : unary = transport,
      streaming = transport;

  const RpcClientTransports.split({
    required this.unary,
    required this.streaming,
  });

  final RpcUnaryTransport? unary;
  final RpcStreamTransport? streaming;

  RpcUnaryTransport requireUnary(String method) {
    return unary ??
        (throw RpcClientConfigurationException.missingUnary(method));
  }

  RpcStreamTransport requireStreaming(String method) {
    return streaming ??
        (throw RpcClientConfigurationException.missingStreaming(method));
  }

  /// The [streaming] transport, when it can also stream inputs.
  RpcInputStreamTransport requireInputStreaming(String method) {
    return switch (streaming) {
      final RpcInputStreamTransport transport => transport,
      _ => throw RpcClientConfigurationException.missingInputStreaming(method),
    };
  }
}

typedef RpcTransport = RpcUnaryTransport;
