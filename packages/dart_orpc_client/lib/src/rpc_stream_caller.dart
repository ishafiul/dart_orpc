import 'dart:async';

import 'package:dart_orpc_core/dart_orpc_core.dart';

import 'rpc_client_exception.dart';
import 'rpc_caller.dart';
import 'rpc_call_options.dart';
import 'rpc_header_field.dart';
import 'rpc_transport.dart';

final class RpcStreamCaller {
  const RpcStreamCaller(this._transport);

  final RpcStreamTransport _transport;

  /// Subscribes to [method] and decodes each event with [decode].
  ///
  /// The stream ends after the first error: a transport failure, an RPC
  /// error, or an event [decode] rejects. Cancelling the subscription cancels
  /// the transport call at once, even while no event is due.
  Stream<T> call<T>({
    required String method,
    Object? input,
    RpcCallOptions? options,
    List<RpcHeaderField> headerFields = const [],
    required RpcResultDecoder<T> decode,
  }) {
    final request = RpcRequest(method: method, input: input);
    final transport = _transport;
    final Stream<Object?> events;
    if (transport is RpcStreamTransportWithOptions &&
        (options != null || headerFields.isNotEmpty)) {
      events = transport.subscribeWithOptions(
        request,
        options: withHeaderFields(options, headerFields),
      );
    } else if (options?.needsTransportSupport ?? false) {
      events = Stream<Object>.error(unsupportedCallOptions(method));
    } else {
      events = transport.subscribe(withInputFields(request, headerFields));
    }
    return _decoded(
      _untilCancelled(events, options?.cancellation),
      decode,
      method: method,
    );
  }
}

/// Calls client-stream and bidirectional procedures.
final class RpcInputStreamCaller {
  const RpcInputStreamCaller(this._transport);

  final RpcInputStreamTransport _transport;

  /// Streams [inputs] to the client-stream procedure [method] and decodes
  /// its result with [decode].
  ///
  /// Only [RpcCallOptions.cancellation] applies: cancelling ends the call
  /// with `CANCELLED` and stops reading [inputs].
  Future<T> clientStream<T>({
    required String method,
    required Stream<Object?> inputs,
    RpcCallOptions? options,
    required RpcResultDecoder<T> decode,
  }) {
    return _open(
      method,
      options,
      decode,
      () => _transport.clientStream(method, inputs),
    ).single;
  }

  /// Streams [inputs] to the bidirectional procedure [method] and decodes
  /// each output with [decode].
  ///
  /// The stream ends after the first error. Cancelling the subscription, or
  /// [RpcCallOptions.cancellation], cancels the call and stops reading
  /// [inputs].
  Stream<T> bidiStream<T>({
    required String method,
    required Stream<Object?> inputs,
    RpcCallOptions? options,
    required RpcResultDecoder<T> decode,
  }) {
    return _open(
      method,
      options,
      decode,
      () => _transport.bidiStream(method, inputs),
    );
  }

  Stream<T> _open<T>(
    String method,
    RpcCallOptions? options,
    RpcResultDecoder<T> decode,
    Stream<Object?> Function() start,
  ) {
    final events = (options?.needsTransportSupport ?? false)
        ? Stream<Object>.error(
            RpcClientConfigurationException(
              'Streamed-input calls do not support per-call headers or '
              'bearer tokens; set them on the transport.',
            ),
          )
        : start();
    return _decoded(
      _untilCancelled(events, options?.cancellation),
      decode,
      method: method,
    );
  }
}

/// [events] decoded with [decode], ending after the first error.
///
/// This is a controller rather than an `async*` loop on purpose: cancelling
/// an `async*` stream that waits in `await for` only reaches the source when
/// its next event arrives, which would leave a quiet server stream open.
Stream<T> _decoded<T>(
  Stream<Object?> events,
  RpcResultDecoder<T> decode, {
  required String method,
}) {
  late final StreamController<T> controller;
  StreamSubscription<Object?>? subscription;

  void fail(Object error, StackTrace stackTrace) {
    final source = subscription;
    subscription = null;
    controller.addError(error, stackTrace);
    unawaited(controller.close());
    unawaited(source?.cancel());
  }

  controller = StreamController<T>(
    onListen: () {
      subscription = events.listen(
        (event) {
          final T value;
          try {
            value = decode(event);
          } on RpcClientException catch (error, stackTrace) {
            fail(error, stackTrace);
            return;
          } on Object catch (error, stackTrace) {
            fail(
              RpcClientException(
                'Failed to decode RPC stream event for "$method": $error',
                kind: RpcClientErrorKind.decoding,
                cause: error,
              ),
              stackTrace,
            );
            return;
          }
          controller.add(value);
        },
        onError: fail,
        onDone: () {
          subscription = null;
          unawaited(controller.close());
        },
      );
    },
    onPause: () => subscription?.pause(),
    onResume: () => subscription?.resume(),
    onCancel: () {
      final source = subscription;
      subscription = null;
      return source?.cancel();
    },
  );
  return controller.stream;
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
  void stop() {
    registration?.dispose();
    if (controller.isClosed) return;
    // The source goes first: closing the controller only completes once a
    // paused listener resumes.
    final source = subscription;
    subscription = null;
    source?.cancel().ignore();
    controller.addError(RpcException.cancelled());
    unawaited(controller.close());
  }

  controller = StreamController<Object?>(
    onListen: () {
      if (cancellation.isCancelled) {
        stop();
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
      registration = cancellation.onCancel(stop);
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
