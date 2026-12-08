import 'dart:async';

import 'package:dart_orpc_core/dart_orpc_core.dart';

/// Per-invocation options for a generated RPC client call.
final class RpcCallOptions {
  const RpcCallOptions({
    this.headers = const {},
    this.bearerToken,
    this.timeout,
    this.cancellation,
  });

  /// Additional headers for this invocation. Needs a transport that
  /// supports per-call options, such as `HttpRpcTransport`.
  final Map<String, String> headers;

  /// Overrides the transport token for this invocation when non-null. Needs
  /// a transport that supports per-call options.
  final String? bearerToken;

  /// How long a unary call may take before it fails with
  /// `DEADLINE_EXCEEDED`. `HttpRpcTransport` also aborts the request. Works
  /// on every transport; streams ignore it (use [cancellation]).
  final Duration? timeout;

  /// Stops the call when cancelled: a unary call fails with `CANCELLED`, and
  /// a stream ends with that error and stops its subscription.
  /// `HttpRpcTransport` also aborts the request. Works on every transport.
  ///
  /// ```dart
  /// final stop = RpcCancellationSource();
  /// final call = client.todo.list(
  ///   options: RpcCallOptions(cancellation: stop.signal),
  /// );
  /// stop.cancel();
  /// ```
  final RpcCancellationSignal? cancellation;

  /// Whether these options carry anything a transport must apply itself.
  bool get needsTransportSupport => headers.isNotEmpty || bearerToken != null;
}

/// Resolves the bearer token used by a client transport.
typedef RpcBearerTokenProvider = FutureOr<String?> Function();

/// The timeout and cancellation of one call, as one trigger. Transports
/// use it to abort their work; [RpcCaller]s use it so every transport
/// honours [RpcCallOptions.timeout] and [RpcCallOptions.cancellation].
final class RpcCallLimits {
  RpcCallLimits._();

  /// The limits of [options], or null when it sets neither.
  static RpcCallLimits? of(RpcCallOptions? options, {required String method}) {
    final timeout = options?.timeout;
    final cancellation = options?.cancellation;
    if (timeout == null && cancellation == null) return null;
    final limits = RpcCallLimits._();
    if (cancellation != null && cancellation.isCancelled) {
      limits._stop(RpcException.cancelled());
      return limits;
    }
    if (timeout != null) {
      limits._timer = Timer(
        timeout,
        () => limits._stop(
          RpcException.deadlineExceeded(
            'RPC call "$method" did not finish within '
            '${timeout.inMilliseconds} ms.',
          ),
        ),
      );
    }
    limits._registration = cancellation?.onCancel(
      () => limits._stop(RpcException.cancelled()),
    );
    return limits;
  }

  final Completer<RpcException> _stopped = Completer<RpcException>();
  Timer? _timer;
  RpcCancellationRegistration? _registration;

  /// Completes, with why, when the call must stop.
  Future<RpcException> get stopped => _stopped.future;

  /// Cancelled when the call must stop, for code that takes a signal.
  RpcCancellationSignal get signal => _source.signal;
  final RpcCancellationSource _source = RpcCancellationSource();

  /// Why the call was stopped, or null while it may go on.
  RpcException? get reason => _reason;
  RpcException? _reason;

  void _stop(RpcException reason) {
    if (_stopped.isCompleted) return;
    _reason = reason;
    _stopped.complete(reason);
    _source.cancel();
    release();
  }

  /// Stops the timer and the cancellation listener once the call is over.
  void release() {
    _timer?.cancel();
    _registration?.dispose();
  }

  /// [call], or the reason the limits stopped it, whichever comes first. A
  /// late result or error of [call] is dropped.
  Future<T> bound<T>(Future<T> call) {
    final reason = _reason;
    if (reason != null) {
      call.ignore();
      return Future.error(reason);
    }
    final result = Completer<T>();
    call.then(
      (value) {
        release();
        if (!result.isCompleted) result.complete(value);
      },
      onError: (Object error, StackTrace stackTrace) {
        release();
        if (!result.isCompleted) result.completeError(error, stackTrace);
      },
    );
    stopped.then((reason) {
      if (!result.isCompleted) result.completeError(reason);
    });
    return result.future;
  }
}
