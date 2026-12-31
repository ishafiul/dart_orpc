import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:rust_http/rust_http.dart';

import '../endpoints/request_context.dart';
import '../message/json_response.dart';
import '../message/rpc_http_request.dart';
import '../message/rpc_http_response.dart';
import '../middleware/cors_policy.dart';
import '../middleware/csrf_policy.dart';
import '../routing/rest_route_registry.dart';
import '../rpc_http_handler.dart';
import '../rpc_http_metrics.dart';
import '../rpc_http_options.dart';
import '../rpc_http_upgrade_handler.dart';
import '../rpc_observer.dart';
import 'cancellation.dart';
import 'http_exchange.dart';
import 'request_ids.dart';
import 'request_reader.dart';
import 'request_tracker.dart';
import 'response_writer.dart';
import 'route_labels.dart';

/// Carries each native request through the app: admission, the server's
/// policies, upgrades, the body, the handler and the response.
final class ExchangeHandler {
  ExchangeHandler({
    required RpcHttpDispatch dispatch,
    required RestRouteRegistry restRoutes,
    required RouteLabels routeLabels,
    required RequestTracker requests,
    required RequestReader reader,
    required RpcHttpServerOptions options,
    required List<RpcHttpUpgradeHandler> upgradeHandlers,
    required RpcContextBindings callBindings,
    required RpcContextFactory? contextFactory,
    required bool Function(HttpRequest request) isHealthProbe,
    required RpcHttpMetricsCollector? metrics,
    required RpcObserver? observer,
  }) : _dispatch = dispatch,
       _restRoutes = restRoutes,
       _routeLabels = routeLabels,
       _requests = requests,
       _reader = reader,
       _options = options,
       _upgradeHandlers = upgradeHandlers,
       _callBindings = callBindings,
       _contextFactory = contextFactory,
       _isHealthProbe = isHealthProbe,
       _metrics = metrics,
       _observer = observer,
       _requestIds = RequestIds(options) {
    // Compiled here, not on first use, so invalid options fail at startup.
    final rateLimit = options.rateLimit;
    _rateLimiter = rateLimit == null ? null : RpcHttpRateLimiter(rateLimit);
    final cors = options.cors;
    _cors = cors == null ? null : CompiledCorsPolicy(cors);
    final csrf = options.csrf ?? const RpcHttpCsrfOptions();
    _csrf = csrf.enabled ? CompiledCsrfPolicy(csrf, cors: _cors) : null;
    _writer = ResponseWriter(
      cors: _cors,
      compress: options.compress,
      metrics: metrics,
    );
  }

  final RpcHttpDispatch _dispatch;
  final RestRouteRegistry _restRoutes;
  final RouteLabels _routeLabels;
  final RequestTracker _requests;
  final RequestReader _reader;
  final RpcHttpServerOptions _options;
  final List<RpcHttpUpgradeHandler> _upgradeHandlers;
  final RpcContextBindings _callBindings;
  final RpcContextFactory? _contextFactory;

  /// Whether a request is a health check, which the concurrent request limit
  /// and the rate limit must not refuse: an orchestrator would restart a busy
  /// app.
  final bool Function(HttpRequest request) _isHealthProbe;
  final RpcHttpMetricsCollector? _metrics;
  final RpcObserver? _observer;
  final RequestIds _requestIds;

  late final RpcHttpRateLimiter? _rateLimiter;
  late final CompiledCorsPolicy? _cors;

  /// Null when [RpcHttpServerOptions.csrf] turns the check off.
  late final CompiledCsrfPolicy? _csrf;
  late final ResponseWriter _writer;

  /// Answers [native], observed by the app's [RpcObserver] when it has one.
  Future<void> handle(HttpRequest native) {
    final observer = _observer;
    if (observer == null) return _run(native, null, null);
    final String requestId;
    try {
      requestId = _requestIds.idFor(native);
    } on Object {
      return _run(native, null, null);
    }
    final RpcCallObservation observation;
    try {
      observation = observer.startCall(
        RpcObservedCallStart(
          transport: RpcTransportKind.http,
          method: native.method,
          path: native.uri.path,
          header: native.headers.value,
          requestId: requestId,
          remoteAddress: native.connectionInfo?.remoteAddress.address,
        ),
      );
    } catch (_) {
      _metrics?.hookErrors++;
      return _run(native, requestId, null);
    }
    return runRpcCallObserved(
      observation,
      () => _run(native, requestId, observation),
    );
  }

  Future<void> _run(
    HttpRequest native,
    String? requestId,
    RpcCallObservation? observation,
  ) async {
    final admitted = _requests.begin(exempt: () => _isHealthProbe(native));
    final exchange = HttpExchange(
      native,
      admitted: admitted,
      options: _options,
      metrics: _metrics,
      observation: observation,
    );
    _metrics?.begin();
    try {
      _readHead(exchange, requestId);
      if (admitted == null) {
        throw RpcException.unavailable(
          _requests.isAccepting
              ? 'Server has reached its concurrent request limit.'
              : 'Server is shutting down.',
        );
      }
      // Awaits only what waits, so a request that needs no Future gets none.
      final answered = _answer(exchange);
      if (answered is Future<void>) await answered;
    } catch (error, stack) {
      await _answerFailure(exchange, error, stack);
    } finally {
      exchange.finish();
      admitted?.end();
      // Send rejections before cancelling input, which can close the socket.
      if (exchange.bodyChunks case final chunks?) {
        try {
          await chunks.cancel();
        } on Object {
          /* Connection may already be gone. */
        }
      }
      exchange.end();
    }
  }

  void _readHead(HttpExchange exchange, String? requestId) {
    exchange.request = _reader.readHead(
      exchange.native,
      cancellation: exchange.cancellation.signal,
      requestId: requestId ?? _requestIds.idFor(exchange.native),
      onError: exchange.report,
    );
    if (exchange.isObserved) {
      exchange.request = _restRoutes.prepareRequest(exchange.request);
      exchange.route = _routeLabels.labelOf(exchange.request);
    }
  }

  /// Answers an admitted request: with a policy's refusal, an upgrade, or
  /// the handler's response.
  FutureOr<void> _answer(HttpExchange exchange) {
    final native = exchange.native;
    _reader.checkHeadSize(native);
    final preflight = _cors?.preflightResponse(exchange.request);
    if (preflight != null) return _writer.write(exchange, preflight);

    final rateLimiter = _rateLimiter;
    final retryAfter = rateLimiter == null || _isHealthProbe(native)
        ? null
        : rateLimiter.check(exchange.request);
    if (retryAfter != null) {
      native.response.persistentConnection = false;
      return _refuse(
        exchange,
        RpcException.resourceExhausted('HTTP request rate limit exceeded.'),
        headers: {'retry-after': '${_wholeSeconds(retryAfter)}'},
      );
    }

    for (final upgradeHandler in _upgradeHandlers) {
      if (upgradeHandler.canHandle(native)) {
        return _upgrade(exchange, upgradeHandler);
      }
    }

    // After upgrades, which are GET, and before the body is read and
    // middleware runs, so a refused body is never decoded.
    if (_csrf?.rejects(exchange.request) ?? false) {
      native.response.persistentConnection = false; // body left unread
      return _refuse(
        exchange,
        RpcException.forbidden(
          'Request rejected as cross-site: its origin is not trusted.',
        ),
      );
    }

    if (RequestReader.hasBody(native)) {
      return _reader.readBody(exchange).then((_) => _callHandler(exchange));
    }
    exchange.cancellation.signal.throwIfCancelled();
    exchange.bodyRead = true;
    return _callHandler(exchange);
  }

  /// Reports [error] and answers it, for a request a policy turns down.
  FutureOr<void> _refuse(
    HttpExchange exchange,
    RpcException error, {
    Map<String, String> headers = const {},
  }) {
    exchange.report(error, StackTrace.current);
    return _writer.write(
      exchange,
      rpcHttpErrorResponse(error, headers: headers),
    );
  }

  /// Hands the connection to [upgradeHandler], unless a page on an untrusted
  /// site asks for it.
  Future<void> _upgrade(
    HttpExchange exchange,
    RpcHttpUpgradeHandler upgradeHandler,
  ) async {
    final request = exchange.request;
    if (_csrf?.rejectsUpgrade(request) ?? false) {
      await _refuse(
        exchange,
        RpcException.forbidden(
          'WebSocket upgrade rejected as cross-site: its origin is not '
          'trusted.',
        ),
      );
      return;
    }
    exchange.watchDisconnect();
    // The connection counts as a stream. It stays a request too until the
    // handler, which may first look up who connects, accepted it.
    final admitted = exchange.admitted;
    admitted?.takeStreamSlot();
    unawaited(
      exchange.native.response.done.then(
        (_) => admitted?.leaveRequestSlot(),
        onError: (_, _) {},
      ),
    );
    final context = await _upgradeContext(request);
    exchange.upgraded = true;
    try {
      await _handOver(exchange, upgradeHandler, context);
      // Or that of the handler's refusal.
      exchange.statusCode = exchange.native.response.statusCode;
    } on Object {
      // A handler that failed before it answered leaves that to the app.
      final response = exchange.native.response;
      exchange.upgraded = response is! RustHttpResponse || response.isClosed;
      if (exchange.upgraded) exchange.statusCode = response.statusCode;
      rethrow;
    }
  }

  Future<void> _handOver(
    HttpExchange exchange,
    RpcHttpUpgradeHandler upgradeHandler,
    RpcContext context,
  ) {
    final request = exchange.request;
    return upgradeHandler.handle(exchange.native, context, (
      Object error,
      StackTrace stackTrace, {
      String? rpcMethod,
      String? callId,
    }) {
      callHook(
        () => _options.onError?.call(
          RpcHttpErrorEvent(
            request: request,
            error: error,
            stackTrace: stackTrace,
            transport: RpcTransportKind.webSocket,
            rpcMethod: rpcMethod,
            callId: callId,
          ),
        ),
        _metrics,
      );
    });
  }

  /// The context calls on an upgraded connection start from.
  Future<RpcContext> _upgradeContext(RpcHttpRequest request) async {
    var bindings = _callBindings;
    // Upgraded connections, such as WebSocket, map errors with the same hook.
    if (_options.mapError case final mapError?) {
      bindings = bindings.withValue(rpcErrorMapperKey, mapError);
    }
    if (request.requestId case final id?) {
      bindings = bindings.withValue(rpcRequestIdKey, id);
    }
    final custom = await _contextFactory?.call(request);
    return custom == null
        ? RpcContext(
            headers: request.headers,
            httpMethod: request.method,
            path: request.decodedPath,
            bindings: bindings,
            cancellation: request.cancellation,
          )
        : custom.copyWith(
            bindings: bindings.merge(custom.bindings),
            cancellation: request.cancellation,
          );
  }

  /// Runs middleware and the endpoint, then writes their response.
  FutureOr<void> _callHandler(HttpExchange exchange) {
    final signal = exchange.cancellation.signal;
    final result = _dispatch(exchange.request);
    if (result is! Future<RpcHttpResponse>) {
      // Answered without waiting: nothing ran that could cancel it.
      signal.throwIfCancelled();
      return _writer.write(exchange, result);
    }
    exchange.watchDisconnect();
    final deadline = _options.handlerTimeout;
    final timed = deadline == null
        ? result
        : result.timeout(
            deadline,
            onTimeout: () => throw RpcException.deadlineExceeded(
              'HTTP handler deadline exceeded.',
            ),
          );
    // When the client leaves or the deadline passes first, the handler goes
    // on, and keeps its slot.
    return untilCancelled(timed, signal).then(
      (response) => _writer.write(exchange, response),
      onError: (Object error, StackTrace stack) {
        exchange.admitted?.track(result);
        Error.throwWithStackTrace(error, stack);
      },
    );
  }

  /// Reports [error] and answers it, or drops the connection when a response
  /// is already under way.
  Future<void> _answerFailure(
    HttpExchange exchange,
    Object error,
    StackTrace stack,
  ) async {
    if (exchange.startedWriting &&
        (error is SocketException || error is HttpException)) {
      exchange.disconnected = true;
    }
    if (exchange.bodyRead) exchange.cancellation.cancel();
    exchange.report(error, stack);
    final mapped = toRpcException(error, stack, mapError: _options.mapError);
    final response = exchange.native.response;
    if (exchange.startedWriting || exchange.disconnected || exchange.upgraded) {
      if (exchange.disconnected) {
        exchange.statusCode = RpcErrorCode.cancelled.statusCode;
      }
      exchange.finishedWriting = true;
      _abortConnection(response);
      return;
    }

    response.headers.clear();
    response.persistentConnection = false;
    try {
      await _writer.write(
        exchange,
        rpcHttpErrorResponse(mapped, onError: exchange.report),
      );
    } catch (_) {
      _abortConnection(response);
    }
  }
}

/// [duration] in seconds, rounded up, and at least one.
int _wholeSeconds(Duration duration) => max(
  1,
  (duration.inMicroseconds + Duration.microsecondsPerSecond - 1) ~/
      Duration.microsecondsPerSecond,
);

void _abortConnection(HttpResponse response) {
  try {
    // detachSocket cannot be used after headers have been written. A response
    // deadline closes the underlying connection even after a partial body.
    response.deadline = Duration.zero;
  } on Object {
    /* The peer or HttpServer may already have closed the connection. */
  }
}
