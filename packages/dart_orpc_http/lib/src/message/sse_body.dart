import 'dart:async';
import 'dart:convert';

import 'package:dart_orpc_core/dart_orpc_core.dart';

/// Encodes [events] as a Server-Sent Events body.
///
/// With a [cursorKey], from `ProcedureMetadata.resumeCursorKey`, each event
/// gets an `id:` line holding its cursor, which an `EventSource` sends back
/// as `Last-Event-ID` when it reconnects.
///
/// [onStopping] gets the future of the cancellation of [events], which ends
/// once their handler has. The body itself does not wait for that.
Stream<List<int>> encodeSseResponseBody(
  Stream<Object?> events, {
  String? cursorKey,
  Duration heartbeatInterval = const Duration(seconds: 15),
  RpcCancellationSignal cancellation = RpcCancellationSignal.none,
  void Function(Object error, StackTrace stackTrace)? onError,
  RpcErrorMapper? mapError,
  void Function(Future<void> stopped)? onStopping,
}) {
  late StreamController<List<int>> controller;
  StreamSubscription<Object?>? subscription;
  Timer? heartbeat;
  RpcCancellationRegistration? cancellationRegistration;
  var terminated = false;

  void addText(String value) {
    if (!controller.isClosed) {
      controller.add(utf8.encode(value));
    }
  }

  /// Cancels [events]. Never fails: an error its cleanup throws can't reach
  /// the client any more, so it goes to [onError].
  Future<void> stopEvents() async {
    heartbeat?.cancel();
    final events = subscription;
    subscription = null;
    try {
      final stopped = events?.cancel();
      if (stopped != null) onStopping?.call(stopped);
      await stopped;
    } on Object catch (error, stack) {
      if (error is RpcException && error.code == RpcErrorCode.cancelled) return;
      onError?.call(error, stack);
    }
  }

  Future<void> terminateWithError(Object error, StackTrace stack) async {
    if (terminated) {
      return;
    }
    terminated = true;
    cancellationRegistration?.dispose();
    cancellationRegistration = null;
    onError?.call(error, stack);
    final rpcError = toRpcException(error, stack, mapError: mapError);
    final encoding = encodeRpcError(rpcError);
    final detailsError = encoding.detailsError;
    if (detailsError != null) {
      onError?.call(detailsError, encoding.detailsStackTrace!);
    }
    addText(
      'event: dart-orpc-error\n'
      'data: ${jsonEncode(encoding.json)}\n\n',
    );
    await stopEvents();
    await controller.close();
  }

  Future<void> complete() async {
    if (terminated) {
      return;
    }
    terminated = true;
    cancellationRegistration?.dispose();
    cancellationRegistration = null;
    addText('event: dart-orpc-complete\ndata: {}\n\n');
    heartbeat?.cancel();
    await controller.close();
  }

  Future<void> cancelFromSignal() async {
    if (terminated) {
      return;
    }
    terminated = true;
    cancellationRegistration?.dispose();
    cancellationRegistration = null;
    await stopEvents();
    if (!controller.isClosed) {
      await controller.close();
    }
  }

  controller = StreamController<List<int>>(
    onListen: () {
      cancellationRegistration = cancellation.onCancel(
        () => unawaited(cancelFromSignal()),
      );
      subscription = events.listen(
        (event) {
          if (terminated) {
            return;
          }
          try {
            final id = cursorKey == null
                ? ''
                : 'id: ${rpcStreamCursorOf(event, cursorKey)}\n';
            addText('${id}data: ${jsonEncode(event)}\n\n');
          } catch (error, stack) {
            unawaited(terminateWithError(error, stack));
          }
        },
        onError: (Object error, StackTrace stackTrace) {
          unawaited(terminateWithError(error, stackTrace));
        },
        onDone: () {
          unawaited(complete());
        },
        cancelOnError: false,
      );
      if (heartbeatInterval > Duration.zero) {
        heartbeat = Timer.periodic(heartbeatInterval, (_) {
          if (!terminated && !controller.isPaused) {
            addText(': dart-orpc-ping\n\n');
          }
        });
      }
    },
    onPause: () => subscription?.pause(),
    onResume: () => subscription?.resume(),
    onCancel: () async {
      terminated = true;
      cancellationRegistration?.dispose();
      cancellationRegistration = null;
      await stopEvents();
    },
  );

  return controller.stream;
}
