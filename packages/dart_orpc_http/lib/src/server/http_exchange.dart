import 'dart:async';
import 'dart:io';

import 'package:dart_orpc_core/dart_orpc_core.dart';

import '../message/rpc_http_request.dart';
import '../rpc_http_metrics.dart';
import '../rpc_http_options.dart';
import '../rpc_observer.dart';
import 'request_tracker.dart';

/// One native request and its response: how far it got, and what its
/// observers are told.
final class HttpExchange {
  HttpExchange(
    this.native, {
    required this.admitted,
    required RpcHttpServerOptions options,
    required RpcHttpMetricsCollector? metrics,
    required RpcCallObservation? observation,
  }) : cancellation = admitted?.cancellation ?? RpcCancellationSource(),
       _options = options,
       _metrics = metrics,
       _observation = observation,
       _watch =
           metrics != null || options.onComplete != null || observation != null
           ? (Stopwatch()..start())
           : null;

  final HttpRequest native;

  /// The slots the exchange holds, or null when it was refused.
  final AdmittedRequest? admitted;
  final RpcCancellationSource cancellation;
  final RpcHttpServerOptions _options;
  final RpcHttpMetricsCollector? _metrics;
  final RpcCallObservation? _observation;

  /// Only started when something reads the elapsed time in [end].
  final Stopwatch? _watch;

  /// Whether metrics, `onComplete` or an observer see this exchange end.
  bool get isObserved => _watch != null;

  /// The request; a bare stand-in until the native request is read.
  RpcHttpRequest get request => _request ??= RpcHttpRequest(
    method: native.method,
    path: '/',
    cancellation: cancellation.signal,
  );
  set request(RpcHttpRequest value) => _request = value;
  RpcHttpRequest? _request;

  /// The chunks of the request body, once something reads them.
  StreamIterator<List<int>>? bodyChunks;

  String route = '/unmatched';
  int statusCode = HttpStatus.internalServerError;
  int receivedBytes = 0;
  int sentBytes = 0;
  bool streaming = false;
  bool upgraded = false;
  bool bodyRead = false;
  bool startedWriting = false;
  bool finishedWriting = false;
  bool disconnected = false;
  bool _finished = false;
  bool _errorReported = false;
  bool _watchesDisconnect = false;

  /// Reports [error] to `onError` and the observer, once per exchange.
  void report(Object error, StackTrace stack) {
    if (_finished) return;
    // Dropped error details accompany the error already reported for this
    // exchange, so they bypass the once-per-exchange limit.
    if (error is! RpcErrorDetailsEncodingException) {
      if (_errorReported) return;
      _errorReported = true;
    }
    _callHook(
      () => _options.onError?.call(
        RpcHttpErrorEvent(request: request, error: error, stackTrace: stack),
      ),
    );
    _callHook(() => _observation?.recordError(error, stack));
  }

  /// Cancels the exchange when its client goes away. Only an exchange that
  /// waits can see it, so call this before the first wait.
  void watchDisconnect() {
    if (_watchesDisconnect) return;
    _watchesDisconnect = true;
    void disconnect([(Object, StackTrace)? failure]) {
      if (finishedWriting || upgraded) return;
      disconnected = true;
      if (failure case (final error, final stack)) report(error, stack);
      cancellation.cancel();
    }

    unawaited(
      native.response.done.then(
        (_) => disconnect(),
        onError: (Object error, StackTrace stack) => disconnect((error, stack)),
      ),
    );
  }

  /// Marks the exchange finished: later errors are not reported, and
  /// whatever it still runs is cancelled.
  void finish() {
    _finished = true;
    cancellation.cancel();
  }

  /// Tells metrics, `onComplete` and the observer how the exchange went.
  void end() {
    final watch = _watch;
    if (watch == null) return;
    final completed = RpcHttpCompletion(
      request: request,
      route: route,
      statusCode: statusCode,
      elapsed: watch.elapsed,
      receivedBytes: receivedBytes,
      sentBytes: sentBytes,
      streaming: streaming,
      disconnected: disconnected,
      failed: _errorReported,
    );
    _metrics?.complete(completed);
    _callHook(() => _options.onComplete?.call(completed));
    _callHook(
      () => _observation?.end(
        RpcObservedCallEnd(
          elapsed: completed.elapsed,
          route: completed.route,
          statusCode: completed.statusCode,
          receivedBytes: completed.receivedBytes,
          sentBytes: completed.sentBytes,
          streaming: completed.streaming,
          disconnected: completed.disconnected,
          failed: completed.failed,
        ),
      ),
    );
  }

  void _callHook(void Function() hook) => callHook(hook, _metrics);
}

/// Calls an application or observer [hook], whose failure is only counted:
/// it must not break the request it observes.
void callHook(void Function() hook, RpcHttpMetricsCollector? metrics) {
  try {
    hook();
  } catch (_) {
    metrics?.hookErrors++;
  }
}
