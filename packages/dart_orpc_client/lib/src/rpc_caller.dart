import 'package:dart_orpc_core/dart_orpc_core.dart';

import 'rpc_client_exception.dart';
import 'rpc_call_options.dart';
import 'rpc_header_field.dart';
import 'rpc_transport.dart';

typedef RpcResultDecoder<T> = T Function(Object? json);

final class RpcCaller {
  const RpcCaller(this._transport);

  final RpcUnaryTransport _transport;

  Future<T> call<T>({
    required String method,
    Object? input,
    RpcCallOptions? options,
    List<RpcHeaderField> headerFields = const [],
    required RpcResultDecoder<T> decode,
  }) async {
    final request = RpcRequest(method: method, input: input);
    final transport = _transport;
    final limits = RpcCallLimits.of(options, method: method);
    final Future<Object?> sent;
    if (transport is RpcUnaryTransportWithOptions &&
        (options != null || headerFields.isNotEmpty)) {
      sent = transport.sendWithOptions(
        request,
        options: withHeaderFields(options, headerFields),
      );
    } else if (options?.needsTransportSupport ?? false) {
      throw unsupportedCallOptions(method);
    } else {
      sent = transport.send(withInputFields(request, headerFields));
    }
    // Every transport honours the timeout and cancellation, also one that
    // cannot abort its own work.
    final response = await (limits == null ? sent : limits.bound(sent));

    try {
      return decode(response);
    } on RpcClientException {
      rethrow;
    } catch (error) {
      throw RpcClientException(
        'Failed to decode RPC response for "$method": $error',
        kind: RpcClientErrorKind.decoding,
        cause: error,
      );
    }
  }
}
