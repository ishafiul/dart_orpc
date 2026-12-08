import 'dart:async';

import 'package:dart_orpc_core/dart_orpc_core.dart';

import 'rpc_client_exception.dart';
import 'rpc_caller.dart';
import 'rpc_call_options.dart';
import 'rpc_transport.dart';

final class RpcStreamCaller {
  const RpcStreamCaller(this._transport);

  final RpcStreamTransport _transport;

  Stream<T> call<T>({
    required String method,
    Object? input,
    RpcCallOptions? options,
    required RpcResultDecoder<T> decode,
  }) async* {
    final request = RpcRequest(method: method, input: input);
    final transport = _transport;
    final Stream<Object?> events;
    if (options != null && transport is RpcStreamTransportWithOptions) {
      events = transport.subscribeWithOptions(request, options: options);
    } else if (options?.needsTransportSupport ?? false) {
      events = Stream<Object>.error(
        RpcClientConfigurationException(
          'Transport does not support per-call RPC options.',
        ),
      );
    } else {
      events = transport.subscribe(request);
    }

    await for (final event in _untilCancelled(events, options?.cancellation)) {
      try {
        yield decode(event);
      } on RpcClientException {
        rethrow;
      } catch (error) {
        throw RpcClientException(
          'Failed to decode RPC stream event for "$method": $error',
          kind: RpcClientErrorKind.decoding,
          cause: error,
        );
      }
    }
  }
}

/// [events] until [cancellation] fires: then the subscription stops and the
/// stream ends with `CANCELLED`.
Stream<Object?> _untilCancelled(
  Stream<Object?> events,
  RpcCancellationSignal? cancellation,
) {
  if (cancellation == null) return events;
  late final StreamController<Object?> controller;
  StreamSubscription<Object?>? subscription;
  RpcCancellationRegistration? registration;
  Future<void> stop() async {
    registration?.dispose();
    if (controller.isClosed) return;
    controller.addError(RpcException.cancelled());
    await controller.close();
    await subscription?.cancel();
  }

  controller = StreamController<Object?>(
    onListen: () {
      if (cancellation.isCancelled) {
        unawaited(stop());
        return;
      }
      subscription = events.listen(
        controller.add,
        onError: controller.addError,
        onDone: () {
          registration?.dispose();
          unawaited(controller.close());
        },
      );
      registration = cancellation.onCancel(() => unawaited(stop()));
    },
    onPause: () => subscription?.pause(),
    onResume: () => subscription?.resume(),
    onCancel: () async {
      registration?.dispose();
      await subscription?.cancel();
    },
  );
  return controller.stream;
}
