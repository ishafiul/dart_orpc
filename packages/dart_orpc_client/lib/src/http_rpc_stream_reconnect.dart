import 'dart:math';

import 'package:dart_orpc_core/dart_orpc_core.dart';

/// How `HttpRpcTransport` continues a server stream after it loses the
/// connection, as `WebSocketReconnectPolicy` does over WebSocket.
///
/// Before attempt `n` it waits `retry.backoff(n)`, and it gives up after
/// `retry.maxAttempts` failed attempts in a row. A connection that delivered
/// an event, or stayed open for [stableAfter], starts them over. A stream
/// that ends on its own or with an error from the procedure is not lost.
///
/// * A stream whose events carry cursors (`@ResumableStream`) resumes after
///   the last event it delivered: the request has its cursor as
///   `Last-Event-ID`.
/// * A stream that has delivered nothing yet subscribes again.
/// * Any other stream fails with a connection error, because subscribing
///   again would deliver its events twice.
///
/// An answer with status 429, 502, 503 or 504 is a failed attempt too: a
/// server that restarts, or the proxy in front of it, sends those.
final class HttpStreamReconnectPolicy {
  const HttpStreamReconnectPolicy({
    this.retry = const RetryPolicy(
      maxAttempts: 8,
      initialDelay: Duration(milliseconds: 250),
      maxDelay: Duration(seconds: 30),
    ),
    this.stableAfter = const Duration(seconds: 10),
    this.delay = const SystemDelay(),
    this.random,
  });

  final RetryPolicy retry;

  /// How long a connection without events must stay open to count as working.
  final Duration stableAfter;

  /// Waits out each backoff; tests pass a `RecordingDelay`.
  final Delay delay;

  /// The jitter source; `null` uses a shared [Random].
  final Random? random;
}
