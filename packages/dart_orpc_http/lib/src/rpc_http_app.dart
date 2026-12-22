import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:rust_http/rust_http.dart';

import 'endpoints/endpoint_options.dart';
import 'endpoints/http_rpc_invoker.dart';
import 'endpoints/request_context.dart';
import 'message/json_response.dart';
import 'message/rpc_http_request.dart';
import 'message/rpc_http_response.dart';
import 'routing/rest_route.dart';
import 'routing/rest_route_registry.dart';
import 'rpc_http_handler.dart';
import 'rpc_http_options.dart';
import 'rpc_observer.dart';
import 'rpc_http_metrics.dart';
import 'middleware/cors_policy.dart';
import 'middleware/csrf_policy.dart';

const int _defaultMaxRequestBodyBytes = 1024 * 1024;
const int _unlimitedNativeBodyBytes = 0x7fffffffffffffff;

/// The keep-alive idle timeout when [RpcHttpServerOptions.idleTimeout] is null.
const Duration _defaultIdleTimeout = Duration(seconds: 30);
const Duration _defaultGracePeriod = Duration(seconds: 30);

/// Reports a failure from an upgraded connection to
/// [RpcHttpServerOptions.onError] as a [RpcTransportKind.webSocket] event.
///
/// Unlike HTTP exchanges, a connection may report any number of errors.
typedef RpcUpgradeErrorReporter = void Function(
  Object error,
  StackTrace stackTrace, {
  String? rpcMethod,
  String? callId,
});

abstract interface class RpcHttpUpgradeHandler {
  bool canHandle(HttpRequest request);

  /// Handles an upgrade [request]. Call failures go to [reportError].
  Future<void> handle(
    HttpRequest request,
    RpcContext context,
    RpcUpgradeErrorReporter reportError,
  );

  Future<void> close({required Duration gracePeriod});
}

final class RpcHttpServer {
  RpcHttpServer._({
    required HttpServer server,
    required _RpcRequestTracker requests,
    required List<RpcHttpUpgradeHandler> upgradeHandlers,
    required Future<void> Function() closeProviders,
    required void Function() onStopped,
  }) : _server = server,
       _requests = requests,
       _upgradeHandlers = upgradeHandlers,
       _closeProviders = closeProviders,
       _onStopped = onStopped;

  final HttpServer _server;
  final _RpcRequestTracker _requests;
  final List<RpcHttpUpgradeHandler> _upgradeHandlers;
  final Future<void> Function() _closeProviders;
  final void Function() _onStopped;
  Future<void>? _closing;

  int get port => _server.port;
  InternetAddress get address => _server.address;

  Future<void> close({
    Duration gracePeriod = _defaultGracePeriod,
    bool force = false,
  }) {
    return _closing ??= _close(gracePeriod: gracePeriod, force: force);
  }

  Future<void> _close({
    required Duration gracePeriod,
    required bool force,
  }) async {
    _requests.stopAccepting();
    (Object, StackTrace)? failure;
    try {
      await _closeServer(gracePeriod: gracePeriod, force: force);
    } catch (error, stackTrace) {
      failure = (error, stackTrace);
    }
    _onStopped();
    try {
      await _closeProviders();
    } catch (error, stackTrace) {
      failure ??= (error, stackTrace);
    }

    final closeFailure = failure;
    if (closeFailure != null) {
      Error.throwWithStackTrace(closeFailure.$1, closeFailure.$2);
    }
  }

  Future<void> _closeServer({
    required Duration gracePeriod,
    required bool force,
  }) async {
    final serverClosing = _server.close(force: force);
    if (force) {
      _requests.cancelAll();
      await Future.wait([
        for (final handler in _upgradeHandlers)
          handler.close(gracePeriod: Duration.zero),
      ]);
      await serverClosing;
      return;
    }

    final handlerClosing = Future.wait([
      for (final handler in _upgradeHandlers)
        handler.close(gracePeriod: gracePeriod),
    ]);
    final drained = await Future.any([
      Future.wait([_requests.whenIdle, handlerClosing]).then((_) => true),
      Future<void>.delayed(gracePeriod).then((_) => false),
    ]);

    if (!drained) {
      _requests.cancelAll();
      await Future.wait([
        for (final handler in _upgradeHandlers)
          handler.close(gracePeriod: Duration.zero),
      ]);
      await _server.close(force: true);
    }
    await serverClosing;
  }
}

final class RpcHttpApp {
  RpcHttpApp({
    required this.procedures,
    RestRouteRegistry? restRoutes,
    this.openApiDocument,
    this.openApiPath = '/openapi.json',
    this.docsHtml,
    this.docsPath = '/docs',
    this.docsBasicAuth,
    this.staticAssets,
    this.health,
    this.metrics,
    this.bindings = const RpcContextBindings.empty(),
    this.appMetadata,
    this.contextFactory,
    this.sseHeartbeatInterval = const Duration(seconds: 15),
    this.sseFlushEachChunk = true,
    this.encodeJsonToBytes = true,
    this.maxRequestBodyBytes = _defaultMaxRequestBodyBytes,
    this.maxConcurrentRequests,
    this.requestBodyIdleTimeout,
    this.serverOptions = const RpcHttpServerOptions(),
    this.observer,
    this.onClose,
    Iterable<RpcHttpUpgradeHandler> upgradeHandlers = const [],
    Iterable<RpcHttpMiddleware> middleware = const [],
    Iterable<RpcHttpRoute> routes = const [],
  }) : restRoutes = _withRoutes(restRoutes, routes),
       upgradeHandlers = List.unmodifiable(upgradeHandlers),
       middleware = List.unmodifiable(middleware) {
    for (final value in [
      maxRequestBodyBytes,
      maxConcurrentRequests,
      serverOptions.maxHeaderBytes,
    ]) {
      if (value != null && value <= 0)
        throw ArgumentError('HTTP limits must be positive.');
    }
    for (final timeout in [
      requestBodyIdleTimeout,
      serverOptions.bodyTimeout,
      serverOptions.handlerTimeout,
      health?.checkTimeout,
    ]) {
      if (timeout != null && timeout <= Duration.zero)
        throw ArgumentError('HTTP deadlines must be positive.');
    }
    _rateLimiter = serverOptions.rateLimit == null
        ? null
        : RpcHttpRateLimiter(serverOptions.rateLimit!);
    _metrics = metrics == null ? null : RpcHttpMetricsCollector();
    final cors = serverOptions.cors;
    _cors = cors == null ? null : CompiledCorsPolicy(cors);
    final csrf = serverOptions.csrf ?? const RpcHttpCsrfOptions();
    _csrf = csrf.enabled ? CompiledCsrfPolicy(csrf, cors: _cors) : null;
    invoker = createHttpRpcInvoker(
      procedures,
      mapError: serverOptions.mapError,
    );
    var callBindings = bindings.withValue(rpcInvokerKey, invoker);
    if (appMetadata case final metadata?) {
      callBindings = callBindings.withValue(rpcAppMetadataKey, metadata);
    }
    _callBindings = callBindings;
    final dispatch = createRpcHttpDispatch(
      procedures: procedures,
      restRoutes: this.restRoutes,
      openApiDocument: openApiDocument,
      openApiPath: openApiPath,
      docsHtml: docsHtml,
      docsPath: docsPath,
      docsBasicAuth: docsBasicAuth,
      staticAssets: staticAssets,
      health: health,
      metrics: metrics,
      metricsCollector: _metrics,
      isReady: () => _requests.isAccepting,
      bindings: _callBindings,
      contextFactory: contextFactory,
      sseHeartbeatInterval: sseHeartbeatInterval,
      sseFlushEachChunk: sseFlushEachChunk,
      encodeJsonToBytes: encodeJsonToBytes,
      mapError: serverOptions.mapError,
      dtoSchemas: appMetadata?.dtoSchemas,
    );
    handler = rpcHttpHandlerWith(dispatch, this.middleware);
    // Without middleware, requests skip the Future the handler returns.
    _dispatch = this.middleware.isEmpty ? dispatch : handler;
  }

  final RpcProcedureRegistry procedures;

  /// The generated REST routes and the hand-written [RpcHttpRoute]s, routed
  /// together.
  final RestRouteRegistry restRoutes;
  final JsonObject? openApiDocument;
  final String openApiPath;
  final String? docsHtml;
  final String docsPath;
  final RpcHttpBasicAuth? docsBasicAuth;
  final RpcHttpStaticOptions? staticAssets;
  final RpcHttpHealthOptions? health;
  final RpcHttpMetricsOptions? metrics;
  final RpcContextBindings bindings;

  /// The procedures and DTO schemas this app serves, bound in every call's
  /// context under [rpcAppMetadataKey] so handlers read them with
  /// `context.appMetadata`. The generated `buildRpcApp` passes it.
  final RpcAppMetadata? appMetadata;
  final RpcContextFactory? contextFactory;
  final Duration sseHeartbeatInterval;
  final bool sseFlushEachChunk;

  /// Successful JSON bodies are UTF-8 bytes by default. Disable it when
  /// middleware still expects `String` bodies.
  final bool encodeJsonToBytes;
  final int? maxRequestBodyBytes;
  final int? maxConcurrentRequests;
  final Duration? requestBodyIdleTimeout;
  final RpcHttpServerOptions serverOptions;
  final FutureOr<void> Function()? onClose;

  /// Observes every HTTP exchange this app serves. See [RpcObserver].
  final RpcObserver? observer;
  final List<RpcHttpUpgradeHandler> upgradeHandlers;
  final List<RpcHttpMiddleware> middleware;
  late final RpcHttpHandler handler;

  /// Calls this app's procedures in-process. Every call's context binds it
  /// under [rpcInvokerKey], so handlers reach it with `context.invoke`.
  late final RpcInvoker invoker;

  /// [bindings] plus [invoker] and [appMetadata]: what every call's context
  /// starts from.
  ///
  /// Transports that build contexts outside this app, such as an in-memory
  /// test transport, start from these so handlers see the same values as
  /// over HTTP or WebSocket.
  RpcContextBindings get callBindings => _callBindings;
  late final RpcContextBindings _callBindings;
  late final RpcHttpDispatch _dispatch;
  late final RpcHttpRateLimiter? _rateLimiter;
  late final RpcHttpMetricsCollector? _metrics;
  late final CompiledCorsPolicy? _cors;

  /// Null when [RpcHttpServerOptions.csrf] turns the check off.
  late final CompiledCsrfPolicy? _csrf;
  final _requests = _RpcRequestTracker();

  /// Request IDs are this random per-app prefix plus a counter: unique within
  /// the app and cheap to make, unlike four secure random draws per request.
  late final String _requestIdPrefix = () {
    final random = Random.secure();
    return [
      for (var i = 0; i < 2; i++)
        random.nextInt(0x100000000).toRadixString(16).padLeft(8, '0'),
    ].join();
  }();
  var _requestIdCounter = 0;
  static final _validRequestId = RegExp(r'^[A-Za-z0-9._-]{1,128}$');
  Future<void>? _providersClosing;
  Future<void>? _closing;
  Future<void>? _listenAttempt;
  RpcHttpServer? _server;
  var _listenPending = false;

  static RestRouteRegistry _withRoutes(
    RestRouteRegistry? restRoutes,
    Iterable<RpcHttpRoute> routes,
  ) {
    if (routes.isEmpty) return restRoutes ?? RestRouteRegistry(const []);
    return RestRouteRegistry([...?restRoutes?.routes, ...routes]);
  }

  /// Calls the unary procedure [method] in-process, as a remote call with
  /// [headers] would run it, without a socket or HTTP middleware.
  ///
  /// The context starts from the app's bindings, with [bindings] on top, so
  /// a caller can be bound directly instead of authenticated from headers.
  /// Guards, validation and [RpcHttpServerOptions.mapError] apply; failures
  /// are [RpcException]s. Inside a handler, prefer `context.invoke`, which
  /// calls as that handler's caller.
  Future<Object?> invoke(
    String method, {
    Object? input,
    Map<String, String> headers = const {},
    RpcContextBindings bindings = const RpcContextBindings.empty(),
    RpcCancellationSignal cancellation = RpcCancellationSignal.none,
  }) => invoker.invoke(
    _invocationContext(headers, bindings, cancellation),
    method,
    input,
  );

  /// Subscribes to the server-stream procedure [method] in-process, like
  /// [invoke].
  Stream<Object?> invokeStream(
    String method, {
    Object? input,
    Map<String, String> headers = const {},
    RpcContextBindings bindings = const RpcContextBindings.empty(),
    RpcCancellationSignal cancellation = RpcCancellationSignal.none,
  }) => invoker.invokeStream(
    _invocationContext(headers, bindings, cancellation),
    method,
    input,
  );

  RpcContext _invocationContext(
    Map<String, String> headers,
    RpcContextBindings bindings,
    RpcCancellationSignal cancellation,
  ) => RpcContext(
    headers: headers,
    bindings: _callBindings.merge(bindings),
    cancellation: cancellation,
  );

  /// Gracefully stops this app and disposes its generated provider container.
  ///
  /// When [listen] has returned a server, this is equivalent to closing that
  /// server. Before listening, it disposes providers without opening a socket.
  Future<void> close({
    Duration gracePeriod = _defaultGracePeriod,
    bool force = false,
  }) {
    return _closing ??= _close(gracePeriod: gracePeriod, force: force);
  }

  Future<void> _close({
    required Duration gracePeriod,
    required bool force,
  }) async {
    var server = _server;
    if (server != null) {
      await server.close(gracePeriod: gracePeriod, force: force);
      return;
    }
    _requests.stopAccepting();
    final listenAttempt = _listenAttempt;
    if (listenAttempt != null) {
      await listenAttempt;
      server = _server;
    }
    if (server != null) {
      await server.close(gracePeriod: gracePeriod, force: force);
      return;
    }
    await _closeProviders();
  }

  Future<void> _closeProviders() {
    return _providersClosing ??= Future<void>.sync(() async {
      try {
        await onClose?.call();
      } finally {
        await observer?.close();
      }
    });
  }

  /// Serves on [port] of [hostname]. With [tls], it serves HTTPS (and WSS
  /// for WebSocket upgrades) instead of plain HTTP; a client that does not
  /// speak TLS gets no answer. A [TlsException] reports PEM that cannot be
  /// used.
  Future<RpcHttpServer> listen(
    int port, {
    String hostname = '0.0.0.0',
    bool shared = false,
    RpcHttpTls? tls,
  }) => _listen(port, hostname, shared, tls);

  /// Serves on the Unix domain socket at [path] instead of a TCP port, for
  /// a reverse proxy or process manager on the same host (macOS and Linux).
  ///
  /// Like `dart:io`, the file must not exist yet (remove a stale one left
  /// by a crash first), and closing the server removes it. With [shared],
  /// other shared listeners of this process, such as the workers of an
  /// [RpcHttpIsolateServer], serve the same path. The server's `port` is 0
  /// and its `address` is the path.
  Future<RpcHttpServer> listenUnix(String path, {bool shared = false}) =>
      _listen(
        0,
        InternetAddress(path, type: InternetAddressType.unix),
        shared,
        null,
      );

  Future<RpcHttpServer> _listen(
    int port,
    Object address,
    bool shared,
    RpcHttpTls? tls,
  ) async {
    if (!_requests.isAccepting)
      throw StateError(
        'This app has been shut down. Create another app to listen again.',
      );
    if (_server != null || _listenPending) {
      throw StateError('This app is already listening.');
    }
    _listenPending = true;
    final listenAttempt = Completer<void>();
    _listenAttempt = listenAttempt.future;
    try {
      // Let the app's timers classify the failure before the native fallback.
      final bodyTimeout =
          [
            const Duration(seconds: 120),
            if (requestBodyIdleTimeout case final timeout?) timeout,
            if (serverOptions.bodyTimeout case final timeout?) timeout,
          ].reduce((a, b) => a > b ? a : b) +
          const Duration(seconds: 1);
      final maxBodySize = maxRequestBodyBytes ?? _unlimitedNativeBodyBytes;
      final idleTimeout = serverOptions.idleTimeout ?? _defaultIdleTimeout;
      final server = tls == null
          ? await RustHttpServer.bind(
              port,
              address: address,
              shared: shared,
              streamRequestBodies: true,
              maxBodySize: maxBodySize,
              maxConnections: serverOptions.maxConnections,
              minBodyBytesPerSecond: serverOptions.minBodyBytesPerSecond,
              idleTimeout: idleTimeout,
              bodyTimeout: bodyTimeout,
            )
          : await RustHttpServer.bindSecure(
              port,
              tls: RustHttpTls(
                certificateChain: tls.certificateChain,
                privateKey: tls.privateKey,
              ),
              address: address,
              shared: shared,
              streamRequestBodies: true,
              maxBodySize: maxBodySize,
              maxConnections: serverOptions.maxConnections,
              minBodyBytesPerSecond: serverOptions.minBodyBytesPerSecond,
              idleTimeout: idleTimeout,
              bodyTimeout: bodyTimeout,
            );
      if (!_requests.isAccepting) {
        await server.close(force: true);
        throw StateError('This app was closed while it was starting.');
      }
      final observed = _observedServer(
        server.address,
        server.port,
        secure: tls != null,
      );
      final rpcServer = RpcHttpServer._(
        server: server,
        requests: _requests,
        upgradeHandlers: upgradeHandlers,
        closeProviders: _closeProviders,
        onStopped: () =>
            _notifyObserver((observer) => observer.serverStopped(observed)),
      );
      _server = rpcServer;
      unawaited(_serve(server));
      _notifyObserver((observer) => observer.serverStarted(observed));
      return rpcServer;
    } finally {
      _listenPending = false;
      _listenAttempt = null;
      listenAttempt.complete();
    }
  }

  void _notifyObserver(void Function(RpcObserver observer) event) {
    final observer = this.observer;
    if (observer == null) return;
    try {
      event(observer);
    } catch (_) {
      _metrics?.hookErrors++;
    }
  }

  /// On a Unix domain socket, [RpcObservedServer.host] is the socket path,
  /// a first `socket` endpoint is its `unix:` URI, and the other URLs are
  /// what a client asks for through it (`http://localhost/rpc`). A URL host
  /// cannot hold the path: hosts are case-insensitive.
  RpcObservedServer _observedServer(
    InternetAddress address,
    int port, {
    required bool secure,
  }) {
    final unix = address.type == InternetAddressType.unix;
    final host = unix || address.isLoopback || !_isAnyAddress(address)
        ? address.address
        : InternetAddress.loopbackIPv4.address;
    Uri url(String plainScheme, String path) {
      final scheme = !secure
          ? plainScheme
          : switch (plainScheme) {
              'http' => 'https',
              'ws' => 'wss',
              _ => plainScheme,
            };
      return unix
          ? Uri(scheme: scheme, host: 'localhost', path: path)
          : Uri(scheme: scheme, host: host, port: port, path: path);
    }

    return RpcObservedServer(
      host: host,
      port: port,
      endpoints: [
        if (unix)
          RpcObservedEndpoint(
            name: 'socket',
            url: Uri(scheme: 'unix', path: host),
          ),
        RpcObservedEndpoint(name: 'rpc', url: url('http', '/rpc')),
        for (final handler in upgradeHandlers)
          if (handler case final RpcHttpEndpointDescriptor described)
            RpcObservedEndpoint(
              name: described.endpointName,
              url: url(described.endpointScheme, described.endpointPath),
            ),
        if (docsHtml != null)
          RpcObservedEndpoint(name: 'docs', url: url('http', docsPath)),
        if (openApiDocument != null)
          RpcObservedEndpoint(name: 'openapi', url: url('http', openApiPath)),
        if (health case final health?)
          RpcObservedEndpoint(name: 'health', url: url('http', health.path)),
        if (metrics case final metrics?)
          RpcObservedEndpoint(name: 'metrics', url: url('http', metrics.path)),
      ],
    );
  }

  static bool _isAnyAddress(InternetAddress address) =>
      address.address == InternetAddress.anyIPv4.address ||
      address.address == InternetAddress.anyIPv6.address;

  Future<void> _serve(HttpServer server) async {
    try {
      await for (final request in server) {
        unawaited(_handle(request));
      }
    } on SocketException {
      // Server socket errors have no request context; request errors are handled below.
    }
  }

  Future<void> _handle(HttpRequest request) {
    final observer = this.observer;
    if (observer == null) return _handleExchange(request, null, null);
    final String requestId;
    try {
      requestId = _requestId(request);
    } on Object {
      return _handleExchange(request, null, null);
    }
    final RpcCallObservation observation;
    try {
      observation = observer.startCall(
        RpcObservedCallStart(
          transport: RpcTransportKind.http,
          method: request.method,
          path: request.uri.path,
          header: request.headers.value,
          requestId: requestId,
          remoteAddress: request.connectionInfo?.remoteAddress.address,
        ),
      );
    } catch (_) {
      _metrics?.hookErrors++;
      return _handleExchange(request, requestId, null);
    }
    return runRpcCallObserved(
      observation,
      () => _handleExchange(request, requestId, observation),
    );
  }

  Future<void> _handleExchange(
    HttpRequest request,
    String? requestId,
    RpcCallObservation? observation,
  ) async {
    final admitted = _requests.begin(maxConcurrentRequests);
    final cancellation = admitted ?? RpcCancellationSource();
    final observed =
        _metrics != null ||
        serverOptions.onComplete != null ||
        observation != null;
    final exchange = _HttpExchange(
      cancellation,
      method: request.method,
      timed: observed,
    );
    _metrics?.begin();
    StreamIterator<List<int>>? requestChunks;
    void report(Object error, StackTrace stack) {
      if (exchange.finished) return;
      // Dropped error details accompany the error already reported for this
      // exchange, so they bypass the once-per-exchange limit.
      if (error is! RpcErrorDetailsEncodingException) {
        if (exchange.errorReported) return;
        exchange.errorReported = true;
      }
      try {
        serverOptions.onError?.call(
          RpcHttpErrorEvent(
            request: exchange.request,
            error: error,
            stackTrace: stack,
          ),
        );
      } catch (_) {
        _metrics?.hookErrors++;
      }
      try {
        observation?.recordError(error, stack);
      } catch (_) {
        _metrics?.hookErrors++;
      }
    }

    // A client that goes away cancels the exchange. Only an exchange that
    // waits can see it, so the listener is added before the first wait.
    exchange.watchDisconnect = () {
      exchange.watchDisconnect = null;
      unawaited(
        request.response.done.then(
          (_) {
            if (!exchange.finishedWriting && !exchange.upgraded) {
              exchange.disconnected = true;
              cancellation.cancel();
            }
          },
          onError: (Object error, StackTrace stack) {
            if (!exchange.finishedWriting && !exchange.upgraded) {
              exchange.disconnected = true;
              report(error, stack);
              cancellation.cancel();
            }
          },
        ),
      );
    };
    try {
      exchange.request = _toRpcRequest(
        request,
        cancellation: cancellation.signal,
        requestId: requestId ?? _requestId(request),
        onError: report,
      );
      if (observed) {
        exchange.request = restRoutes.prepareRequest(exchange.request);
        exchange.route = _routeLabel(exchange.request);
      }
      if (admitted == null) {
        throw RpcException.unavailable(
          _requests.isAccepting
              ? 'Server has reached its concurrent request limit.'
              : 'Server is shutting down.',
        );
      }
      _checkHeaderLimit(request);
      final preflight = _cors?.preflightResponse(exchange.request);
      if (preflight != null) {
        await _writeResponse(request, preflight, exchange);
        return;
      }
      final retryAfter = _rateLimiter?.check(exchange.request);
      if (retryAfter != null) {
        final error = RpcException.resourceExhausted(
          'HTTP request rate limit exceeded.',
        );
        report(error, StackTrace.current);
        request.response.persistentConnection = false;
        await _writeResponse(
          request,
          rpcHttpErrorResponse(
            error,
            headers: {
              'retry-after':
                  '${max(1, (retryAfter.inMicroseconds + Duration.microsecondsPerSecond - 1) ~/ Duration.microsecondsPerSecond)}',
            },
          ),
          exchange,
        );
        return;
      }
      for (final upgradeHandler in upgradeHandlers) {
        if (upgradeHandler.canHandle(request)) {
          if (_csrf?.rejectsUpgrade(exchange.request) ?? false) {
            final error = RpcException.forbidden(
              'WebSocket upgrade rejected as cross-site: its origin is not '
              'trusted.',
            );
            report(error, StackTrace.current);
            await _writeResponse(
              request,
              rpcHttpErrorResponse(error),
              exchange,
            );
            return;
          }
          exchange.watchDisconnect?.call();
          final context = await _createContext(exchange.request);
          exchange.upgraded = true;
          exchange.statusCode = HttpStatus.switchingProtocols;
          final upgradeRequest = exchange.request;
          await upgradeHandler.handle(request, context, (
            Object error,
            StackTrace stackTrace, {
            String? rpcMethod,
            String? callId,
          }) {
            try {
              serverOptions.onError?.call(
                RpcHttpErrorEvent(
                  request: upgradeRequest,
                  error: error,
                  stackTrace: stackTrace,
                  transport: RpcTransportKind.webSocket,
                  rpcMethod: rpcMethod,
                  callId: callId,
                ),
              );
            } catch (_) {
              _metrics?.hookErrors++;
            }
          });
          return;
        }
      }
      // After upgrades, which are GET, and before the body is read and
      // middleware runs, so a refused body is never decoded.
      if (_csrf?.rejects(exchange.request) ?? false) {
        final error = RpcException.forbidden(
          'Request rejected as cross-site: its origin is not trusted.',
        );
        report(error, StackTrace.current);
        request.response.persistentConnection = false; // body left unread
        await _writeResponse(request, rpcHttpErrorResponse(error), exchange);
        return;
      }
      // HTTP/1.1: no Content-Length and no chunked encoding means no body, so
      // most GETs skip the body stream entirely.
      if (request.contentLength == 0 ||
          (request.contentLength < 0 &&
              !request.headers.chunkedTransferEncoding)) {
        cancellation.signal.throwIfCancelled();
        exchange.bodyRead = true;
      } else {
        exchange.watchDisconnect?.call();
        requestChunks = StreamIterator(
          _cancellableChunks(request, cancellation.signal),
        );
        final bytes = await _readRequestBody(request, requestChunks, exchange);
        exchange.bodyRead = true;
        exchange.request = exchange.request.copyWith(bodyBytes: bytes);
      }
      final result = _dispatch(exchange.request);
      final RpcHttpResponse response;
      if (result is Future<RpcHttpResponse>) {
        exchange.watchDisconnect?.call();
        final deadline = serverOptions.handlerTimeout;
        response = await _untilCancelled(
          deadline == null
              ? result
              : result.timeout(
                  deadline,
                  onTimeout: () {
                    throw RpcException.deadlineExceeded(
                      'HTTP handler deadline exceeded.',
                    );
                  },
                ),
          cancellation.signal,
        );
      } else {
        // Answered without waiting: nothing ran that could cancel it.
        cancellation.signal.throwIfCancelled();
        response = result;
      }
      final written = _writeResponse(request, response, exchange);
      if (written is Future<void>) await written;
    } catch (error, stack) {
      if (exchange.startedWriting &&
          (error is SocketException || error is HttpException))
        exchange.disconnected = true;
      if (exchange.bodyRead) cancellation.cancel();
      report(error, stack);
      final mapped = error is RpcException
          ? error
          : error is FormatException
          ? RpcException.badRequest('Request body must be valid UTF-8.')
          : toRpcException(error, stack, mapError: serverOptions.mapError);
      if (!exchange.startedWriting &&
          !exchange.disconnected &&
          !exchange.upgraded) {
        request.response.headers.clear();
        request.response.persistentConnection = false;
        try {
          await _writeResponse(
            request,
            rpcHttpErrorResponse(mapped, onError: report),
            exchange,
          );
        } catch (_) {
          await _abortConnection(request.response);
        }
      } else {
        if (exchange.disconnected)
          exchange.statusCode = RpcErrorCode.cancelled.statusCode;
        exchange.finishedWriting = true;
        await _abortConnection(request.response);
      }
    } finally {
      exchange.finished = true;
      cancellation.cancel();
      if (admitted != null) _requests.end(admitted);
      // Send rejections before cancelling input, which can close the socket.
      if (requestChunks != null) {
        try {
          await requestChunks.cancel();
        } on Object {
          /* Connection may already be gone. */
        }
      }
      if (observed) {
        final completed = RpcHttpCompletion(
          request: exchange.request,
          route: exchange.route,
          statusCode: exchange.statusCode,
          elapsed: exchange.watch!.elapsed,
          receivedBytes: exchange.receivedBytes,
          sentBytes: exchange.sentBytes,
          streaming: exchange.streaming,
          disconnected: exchange.disconnected,
          failed: exchange.errorReported,
        );
        _metrics?.complete(completed);
        try {
          serverOptions.onComplete?.call(completed);
        } catch (_) {
          _metrics?.hookErrors++;
        }
        try {
          observation?.end(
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
          );
        } catch (_) {
          _metrics?.hookErrors++;
        }
      }
    }
  }

  /// Writes [response]. A buffered body needs no Future.
  FutureOr<void> _writeResponse(
    HttpRequest native,
    RpcHttpResponse response,
    _HttpExchange exchange,
  ) {
    final cors = _cors;
    if (cors != null) response = cors.applyResponse(exchange.request, response);
    if (serverOptions.compress)
      response = _compressResponse(exchange.request, response);
    exchange.statusCode = response.statusCode;
    final output = native.response;
    output.statusCode = response.statusCode;
    response.headers.forEach(output.headers.set);
    if (response.cookies.isNotEmpty) output.cookies.addAll(response.cookies);
    for (final entry in response.headerValues.entries) {
      for (final value in entry.value) {
        output.headers.add(entry.key, value);
      }
    }
    if (exchange.request.requestId case final id?)
      output.headers.set('x-request-id', id);
    // Only parse the content type when it can be SSE.
    final contentType = output.headers.value(HttpHeaders.contentTypeHeader);
    final isSse =
        contentType != null &&
        contentType.toLowerCase().contains('text/event-stream') &&
        output.headers.contentType?.mimeType == 'text/event-stream';
    if (isSse || response.statusCode == 206)
      output.headers.set('content-encoding', 'identity');
    if (native.method == 'HEAD' ||
        response.statusCode == 204 ||
        response.statusCode == 304) {
      return _finishWriting(output, exchange);
    }
    switch (response.content) {
      case RpcBufferedHttpBody(:final value):
        if (value != null) {
          final bytes = value is List<int>
              ? value
              : utf8.encode(value.toString());
          exchange.startedWriting = true;
          exchange.sentBytes += bytes.length;
          output.add(bytes);
        }
        return _finishWriting(output, exchange);
      case RpcStreamingHttpBody(:final chunks, :final flushEachChunk):
        exchange.watchDisconnect?.call();
        return _writeStream(output, chunks, flushEachChunk, exchange);
    }
  }

  /// Ends [output]. rust_http sends a whole response without a Future.
  FutureOr<void> _finishWriting(HttpResponse output, _HttpExchange exchange) {
    exchange.finishedWriting = true;
    if (output is RustHttpResponse) {
      output.end();
      return null;
    }
    return output.close();
  }

  Future<void> _writeStream(
    HttpResponse output,
    Stream<List<int>> chunks,
    bool flushEachChunk,
    _HttpExchange exchange,
  ) async {
    exchange.streaming = true;
    _metrics?.beginStream();
    final counted =
        _cancellableChunks(
          chunks,
          exchange.cancellation.signal,
          onConsumerCancel: () {
            exchange.disconnected = true;
            exchange.statusCode = RpcErrorCode.cancelled.statusCode;
            exchange.request.onError?.call(
              RpcException.cancelled('HTTP consumer disconnected.'),
              StackTrace.current,
            );
            exchange.cancellation.cancel();
          },
        ).map((bytes) {
          exchange.startedWriting = true;
          exchange.sentBytes += bytes.length;
          return bytes;
        });
    if (flushEachChunk) {
      output.bufferOutput = false;
    }
    // IOSink owns stream cancellation on socket failure. Disabling output
    // buffering retains immediate SSE delivery without a manual write loop.
    await output.addStream(counted);
    exchange.finishedWriting = true;
    await output.close();
  }

  Future<List<int>> _readRequestBody(
    HttpRequest request,
    StreamIterator<List<int>> chunks,
    _HttpExchange exchange,
  ) async {
    if (request.contentLength == 0) return const [];
    final limit = maxRequestBodyBytes;
    if (limit != null && request.contentLength > limit) {
      throw RpcException.payloadTooLarge(
        'Request body exceeds the maximum allowed size of $limit bytes.',
      );
    }
    final bytes = BytesBuilder(copy: false);
    final clock = Stopwatch()..start();
    while (true) {
      final total = serverOptions.bodyTimeout;
      final remaining = total == null ? null : total - clock.elapsed;
      if (remaining != null && remaining <= Duration.zero)
        throw RpcException.requestTimeout('Request body deadline exceeded.');
      final idle = requestBodyIdleTimeout;
      final wait = remaining == null
          ? idle
          : idle == null || remaining < idle
          ? remaining
          : idle;
      final next = chunks.moveNext();
      final bool available;
      try {
        available = await (wait == null
            ? next
            : next.timeout(
                wait,
                onTimeout: () => throw RpcException.requestTimeout(
                  remaining != null && (idle == null || remaining <= idle)
                      ? 'Request body deadline exceeded.'
                      : 'Request body idle timeout exceeded.',
                ),
              ));
      } on RustHttpBodyException catch (error) {
        throw switch (error.statusCode) {
          HttpStatus.requestTimeout => RpcException.requestTimeout(
            'Request body idle timeout exceeded.',
          ),
          HttpStatus.requestEntityTooLarge => RpcException.payloadTooLarge(
            limit == null
                ? 'Request body exceeds the HTTP server size limit.'
                : 'Request body exceeds the maximum allowed size of $limit bytes.',
          ),
          _ => RpcException.badRequest('Invalid request body.'),
        };
      }
      if (!available) break;
      final chunk = chunks.current;
      exchange.receivedBytes += chunk.length;
      if (limit != null && exchange.receivedBytes > limit) {
        throw RpcException.payloadTooLarge(
          'Request body exceeds the maximum allowed size of $limit bytes.',
        );
      }
      bytes.add(chunk);
    }
    exchange.cancellation.signal.throwIfCancelled();
    return bytes.takeBytes().asUnmodifiableView();
  }

  RpcHttpRequest _toRpcRequest(
    HttpRequest request, {
    required RpcCancellationSignal cancellation,
    String? requestId,
    void Function(Object, StackTrace)? onError,
  }) {
    final uri = request.uri;
    return nativeRpcHttpRequest(
      method: request.method,
      path: uri.path.isEmpty ? '/' : uri.path,
      uri: uri,
      remoteAddress: () => request.connectionInfo?.remoteAddress.address,
      headers: adoptRpcHeaders(
        _NativeHeaderMap(request.headers),
        lowercaseNames: true,
      ),
      queryParameters: uri.hasQuery ? uri.queryParameters : const {},
      queryParametersAll: uri.hasQuery
          ? Map.unmodifiable(
              uri.queryParametersAll.map(
                (key, values) =>
                    MapEntry(key, List<String>.unmodifiable(values)),
              ),
            )
          : const {},
      cancellation: cancellation,
      requestId: requestId,
      onError: onError,
    );
  }

  Future<RpcContext> _createContext(RpcHttpRequest request) async {
    var effectiveBindings = _callBindings;
    // Upgraded connections, such as WebSocket, map errors with the same hook.
    if (serverOptions.mapError case final mapError?)
      effectiveBindings = effectiveBindings.withValue(
        rpcErrorMapperKey,
        mapError,
      );
    if (request.requestId case final id?)
      effectiveBindings = effectiveBindings.withValue(rpcRequestIdKey, id);
    final custom = await contextFactory?.call(request);
    return custom == null
        ? RpcContext(
            headers: request.headers,
            httpMethod: request.method,
            path: request.decodedPath,
            bindings: effectiveBindings,
            cancellation: request.cancellation,
          )
        : custom.copyWith(
            bindings: effectiveBindings.merge(custom.bindings),
            cancellation: request.cancellation,
          );
  }

  String _requestId(HttpRequest request) {
    final incoming = serverOptions.trustRequestId
        ? request.headers['x-request-id']?.singleOrNull
        : null;
    if (incoming != null && _validRequestId.hasMatch(incoming)) return incoming;
    final factory = serverOptions.requestIdFactory;
    if (factory == null) {
      _requestIdCounter = (_requestIdCounter + 1) & 0xffffffffffff;
      return '$_requestIdPrefix${_requestIdCounter.toRadixString(16).padLeft(16, '0')}';
    }
    final created = factory();
    if (!_validRequestId.hasMatch(created))
      throw StateError('requestIdFactory returned an invalid request ID.');
    return created;
  }

  void _checkHeaderLimit(HttpRequest request) {
    final limit = serverOptions.maxHeaderBytes;
    if (limit == null) return;
    var size = utf8
        .encode('${request.method} ${request.uri} HTTP/1.1\r\n')
        .length;
    request.headers.forEach((name, values) {
      for (final value in values) {
        size += utf8.encode('$name: $value\r\n').length;
      }
    });
    if (size + 2 > limit)
      throw const RpcException(
        code: RpcErrorCode.headersTooLarge,
        message: 'HTTP request headers exceed the maximum allowed size.',
      );
  }

  String _routeLabel(RpcHttpRequest request) {
    final path = request.path;
    final route = restRoutes.matchRequest(request)?.route;
    if (route != null) return route.path;
    if (path == '/rpc') return '/rpc';
    // One label for every procedure keeps metric cardinality bounded. Only
    // POST: a GET under /rpc is a WebSocket upgrade or a refused call.
    if (path.startsWith('/rpc/') && request.method == 'POST') {
      return '/rpc/:method';
    }
    for (final known in [
      openApiPath,
      docsPath,
      health?.path,
      health?.readinessPath,
      health?.livenessPath,
      metrics?.path,
    ]) {
      if (known != null && path == known) return known;
    }
    return '/unmatched';
  }
}

final class _HttpExchange {
  _HttpExchange(
    this.cancellation, {
    required String method,
    required bool timed,
  }) : _method = method,
       watch = timed ? (Stopwatch()..start()) : null;
  final RpcCancellationSource cancellation;
  final String _method;

  /// Only started when metrics or `onComplete` will read the elapsed time.
  final Stopwatch? watch;

  /// Adds the disconnect listener; null once added.
  void Function()? watchDisconnect;
  bool upgraded = false;

  /// The request; a bare stand-in until the native request is read.
  RpcHttpRequest get request => _request ??= RpcHttpRequest(
    method: _method,
    path: '/',
    cancellation: cancellation.signal,
  );
  set request(RpcHttpRequest value) => _request = value;
  RpcHttpRequest? _request;
  String route = '/unmatched';
  int statusCode = 500;
  int receivedBytes = 0;
  int sentBytes = 0;
  bool streaming = false;
  bool startedWriting = false;
  bool finishedWriting = false;
  bool finished = false;
  bool disconnected = false;
  bool errorReported = false;
  bool bodyRead = false;
}

/// A native request's headers as a map of lowercase names to values
/// (several joined with `,`), copied on first use: most requests read none.
final class _NativeHeaderMap extends MapBase<String, String> {
  _NativeHeaderMap(this._headers);

  final HttpHeaders _headers;

  late final Map<String, String> _map = () {
    final map = <String, String>{};
    _headers.forEach((key, values) {
      if (values.isNotEmpty)
        // Transports send lowercase names; toLowerCase returns the same
        // string then, and keeps the lowercaseNames promise if one doesn't.
        map[key.toLowerCase()] = values.length == 1
            ? values.single
            : values.join(',');
    });
    return map;
  }();

  @override
  String? operator [](Object? key) => _map[key];

  @override
  bool containsKey(Object? key) => _map.containsKey(key);

  @override
  int get length => _map.length;

  @override
  bool get isEmpty => _map.isEmpty;

  @override
  bool get isNotEmpty => _map.isNotEmpty;

  @override
  Iterable<String> get keys => _map.keys;

  @override
  Iterable<MapEntry<String, String>> get entries => _map.entries;

  @override
  void forEach(void Function(String key, String value) action) =>
      _map.forEach(action);

  @override
  void operator []=(String key, String value) =>
      throw UnsupportedError('Request headers are read-only.');

  @override
  String? remove(Object? key) =>
      throw UnsupportedError('Request headers are read-only.');

  @override
  void clear() => throw UnsupportedError('Request headers are read-only.');
}

Stream<List<int>> _cancellableChunks(
  Stream<List<int>> input,
  RpcCancellationSignal signal, {
  void Function()? onConsumerCancel,
}) {
  late StreamController<List<int>> controller;
  StreamSubscription<List<int>>? subscription;
  var ended = false;
  var failed = false;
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
            await subscription?.cancel();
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
      await subscription?.cancel();
    },
  );
  return controller.stream;
}

RpcHttpResponse _compressResponse(
  RpcHttpRequest request,
  RpcHttpResponse response,
) {
  final contentType =
      lookupRestHeader(
        response.headers,
        'content-type',
      )?.split(';').first.toLowerCase() ??
      '';
  final compressible =
      contentType.startsWith('text/') && contentType != 'text/event-stream' ||
      const {
        'application/json',
        'application/javascript',
        'application/xml',
        'image/svg+xml',
      }.contains(contentType) ||
      contentType.endsWith('+json');
  if (!compressible ||
      response.statusCode == 206 ||
      response.statusCode == 204 ||
      response.statusCode == 304 ||
      lookupRestHeader(response.headers, 'content-encoding') != null)
    return response;
  final headers = <String, String>{...response.headers};
  final vary =
      lookupRestHeader(
        headers,
        'vary',
      )?.split(',').map((value) => value.trim()).toList() ??
      <String>[];
  if (!vary.any(
    (value) => value.toLowerCase() == 'accept-encoding' || value == '*',
  ))
    vary.add('Accept-Encoding');
  headers.removeWhere((key, _) => key.toLowerCase() == 'vary');
  headers['vary'] = vary.join(', ');
  double? gzipQuality;
  double? wildcardQuality;
  for (final value
      in (lookupRestHeader(request.headers, 'accept-encoding') ?? '').split(
        ',',
      )) {
    final parts = value.trim().toLowerCase().split(';');
    var quality = 1.0;
    for (final parameter in parts.skip(1)) {
      final pair = parameter.trim().split('=');
      if (pair.first == 'q')
        quality = pair.length == 2 ? double.tryParse(pair[1]) ?? 0 : 0;
    }
    if (!quality.isFinite || quality < 0 || quality > 1) quality = 0;
    if (parts.first == 'gzip') gzipQuality = quality;
    if (parts.first == '*') wildcardQuality = quality;
  }
  if ((gzipQuality ?? wildcardQuality ?? 0) <= 0)
    return response.copyWith(headers: headers);
  headers.removeWhere((key, _) => key.toLowerCase() == 'content-length');
  headers['content-encoding'] = 'gzip';
  if (request.method == 'HEAD') return response.copyWith(headers: headers);
  switch (response.content) {
    case RpcBufferedHttpBody(:final value):
      if (value == null) return response.copyWith(headers: headers);
      final encoded = gzip.encode(
        value is List<int> ? value : utf8.encode(value.toString()),
      );
      headers['content-length'] = '${encoded.length}';
      return response.copyWith(
        headers: headers,
        content: RpcBufferedHttpBody(encoded),
      );
    case RpcStreamingHttpBody(:final chunks, :final flushEachChunk):
      return response.copyWith(
        headers: headers,
        content: RpcStreamingHttpBody(
          chunks.transform(gzip.encoder),
          flushEachChunk: flushEachChunk,
        ),
      );
  }
}

Future<void> _abortConnection(HttpResponse response) async {
  try {
    // detachSocket cannot be used after headers have been written. A response
    // deadline closes the underlying connection even after a partial body.
    response.deadline = Duration.zero;
  } on Object {
    /* The peer or HttpServer may already have closed the connection. */
  }
}

final class _RpcRequestTracker {
  final Set<RpcCancellationSource> _active = {};
  Completer<void>? _idle;
  var _accepting = true;

  bool get isAccepting => _accepting;

  RpcCancellationSource? begin(int? limit) {
    if (!_accepting || (limit != null && _active.length >= limit)) {
      return null;
    }
    final source = RpcCancellationSource();
    _active.add(source);
    return source;
  }

  void stopAccepting() {
    _accepting = false;
  }

  void end(RpcCancellationSource source) {
    _active.remove(source);
    if (_active.isEmpty) {
      _idle?.complete();
      _idle = null;
    }
  }

  Future<void> get whenIdle {
    if (_active.isEmpty) {
      return Future<void>.value();
    }
    return (_idle ??= Completer<void>()).future;
  }

  void cancelAll() {
    for (final source in _active.toList(growable: false)) {
      source.cancel();
    }
  }
}

/// Completes with [future], or with [RpcException.cancelled] if [signal] is
/// cancelled first. The listener is removed once [future] completes, so a
/// request that finishes normally never builds or throws an exception.
Future<T> _untilCancelled<T>(Future<T> future, RpcCancellationSignal signal) {
  if (signal.isCancelled) return Future<T>.error(RpcException.cancelled());
  final completer = Completer<T>.sync();
  final registration = signal.onCancel(() {
    if (!completer.isCompleted)
      completer.completeError(RpcException.cancelled());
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
