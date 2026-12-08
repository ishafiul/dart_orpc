import 'package:dart_orpc_core/dart_orpc_core.dart';

import 'http_rpc_interceptor.dart';

/// Decides whether a failed attempt is retried. Exactly one of [response]
/// (an answer the server gave) and [error] (the attempt threw) is set.
typedef RpcRetryCondition = bool Function(
  HttpRpcRequest request,
  HttpRpcResponse? response,
  Object? error,
);

/// Retries a call the server refused before running it, with exponential
/// backoff: an opt-in interceptor for `HttpRpcTransport`.
///
/// ```dart
/// HttpRpcTransport(
///   baseUrl: 'https://api.example.com',
///   interceptors: [RpcRetryInterceptor()],
/// );
/// ```
///
/// By default it retries only answers that say the call did not run:
/// HTTP 503 (`UNAVAILABLE`, such as a concurrency limit or a shutdown) and
/// 429 (`RESOURCE_EXHAUSTED`, a rate limit), waiting at least as long as
/// their `Retry-After` header asks. That is safe for writes too. A failed
/// connection may have run the call, so it is retried only when [retryIf]
/// says so, for example for idempotent methods:
///
/// ```dart
/// RpcRetryInterceptor(
///   retryIf: (request, response, error) =>
///       RpcRetryInterceptor.retryRefused(request, response, error) ||
///       (error is RpcClientException &&
///           error.kind == RpcClientErrorKind.connection &&
///           request.rpcRequest.method.endsWith('.get')),
/// );
/// ```
///
/// A call stopped by its own `RpcCallOptions.timeout` or `cancellation` is
/// never retried.
final class RpcRetryInterceptor implements RpcInterceptorCore {
  const RpcRetryInterceptor({
    this.policy = const RetryPolicy(),
    this.retryIf = retryRefused,
    this.delay = const SystemDelay(),
  });

  /// Attempts and backoff; [RetryPolicy.maxAttempts] counts the first one.
  final RetryPolicy policy;
  final RpcRetryCondition retryIf;

  /// How waits happen; `RecordingDelay` in tests.
  final Delay delay;

  /// The default [retryIf]: answers with HTTP 503 or 429.
  static bool retryRefused(
    HttpRpcRequest request,
    HttpRpcResponse? response,
    Object? error,
  ) =>
      response != null &&
      (response.statusCode == 503 || response.statusCode == 429);

  @override
  Future<HttpRpcResponse> intercept(
    HttpRpcRequest request,
    HttpRpcHandler next,
  ) async {
    for (var attempt = 1; ; attempt++) {
      final HttpRpcResponse response;
      try {
        response = await next.next(request);
      } on Object catch (error) {
        if (attempt >= policy.maxAttempts ||
            request.cancellation.isCancelled ||
            _stoppedByCaller(error) ||
            !retryIf(request, null, error)) {
          rethrow;
        }
        await delay.wait(
          policy.backoff(attempt),
          cancellation: request.cancellation,
        );
        continue;
      }
      if (response.statusCode < 400 ||
          attempt >= policy.maxAttempts ||
          request.cancellation.isCancelled ||
          !retryIf(request, response, null)) {
        return response;
      }
      await delay.wait(
        _wait(attempt, response),
        cancellation: request.cancellation,
      );
    }
  }

  /// The backoff, or longer when the server's `Retry-After` asks for it,
  /// within [RetryPolicy.maxDelay].
  Duration _wait(int attempt, HttpRpcResponse response) {
    final backoff = policy.backoff(attempt);
    final seconds = int.tryParse(response.headers['retry-after']?.trim() ?? '');
    if (seconds == null || seconds < 0) return backoff;
    final asked = Duration(seconds: seconds);
    final longer = asked > backoff ? asked : backoff;
    return longer > policy.maxDelay ? policy.maxDelay : longer;
  }

  static bool _stoppedByCaller(Object error) =>
      error is RpcException &&
      (error.code == RpcErrorCode.cancelled ||
          error.code == RpcErrorCode.deadlineExceeded);
}
