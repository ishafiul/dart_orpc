import 'dart:async';

import 'package:dart_orpc_core/dart_orpc_core.dart';

/// The chunks of [input], ending early when [signal] is cancelled.
/// [onConsumerCancel] runs when the listener goes away before the end, and
/// [onStopping] with the future of the [input]'s cancellation, which ends once
/// what produces it has.
Stream<List<int>> cancellableChunks(
  Stream<List<int>> input,
  RpcCancellationSignal signal, {
  void Function()? onConsumerCancel,
  void Function(Future<void> stopped)? onStopping,
}) {
  late StreamController<List<int>> controller;
  StreamSubscription<List<int>>? subscription;
  var ended = false;
  var failed = false;
  var cleanupErrorSent = false;
  Future<void>? cancelInput() {
    final stopped = subscription?.cancel();
    if (stopped != null) onStopping?.call(stopped);
    return stopped;
  }

  controller = StreamController<List<int>>(
    onListen: () {
      if (signal.isCancelled) {
        ended = true;
        unawaited(controller.close());
        return;
      }
      subscription = input.listen(
        controller.add,
        onError: (Object error, StackTrace stack) {
          failed = true;
          controller.addError(error, stack);
        },
        onDone: () {
          ended = true;
          unawaited(controller.close());
        },
      );
      unawaited(
        signal.cancelled.then((_) async {
          if (!ended) {
            ended = true;
            try {
              await cancelInput();
            } on Object catch (error, stack) {
              // Nobody awaits this, so an error of the input's cleanup goes
              // to the listener.
              cleanupErrorSent = true;
              controller.addError(error, stack);
            }
            await controller.close();
          }
        }),
      );
    },
    onPause: () => subscription?.pause(),
    onResume: () => subscription?.resume(),
    onCancel: () async {
      if (!ended && !failed && !signal.isCancelled) onConsumerCancel?.call();
      ended = true;
      try {
        await cancelInput();
      } on Object {
        // Also runs when the stream is done, after its errors.
        if (!cleanupErrorSent) rethrow;
      }
    },
  );
  return controller.stream;
}

/// Completes with [future], or with [RpcException.cancelled] if [signal] is
/// cancelled first. The listener is removed once [future] completes, so a
/// request that finishes normally never builds or throws an exception.
Future<T> untilCancelled<T>(Future<T> future, RpcCancellationSignal signal) {
  if (signal.isCancelled) return Future<T>.error(RpcException.cancelled());
  final completer = Completer<T>.sync();
  final registration = signal.onCancel(() {
    if (!completer.isCompleted) {
      completer.completeError(RpcException.cancelled());
    }
  });
  future.then(
    (value) {
      registration.dispose();
      if (!completer.isCompleted) completer.complete(value);
    },
    onError: (Object error, StackTrace stack) {
      registration.dispose();
      if (!completer.isCompleted) completer.completeError(error, stack);
    },
  );
  return completer.future;
}
