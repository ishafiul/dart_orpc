import 'dart:async';
import 'dart:io';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:rust_http/rust_http.dart';

import 'endpoints/endpoint_options.dart';
import 'endpoints/http_rpc_invoker.dart';
import 'endpoints/request_context.dart';
import 'routing/request_path.dart';
import 'routing/rest_route.dart';
import 'routing/rest_route_registry.dart';
import 'rpc_http_handler.dart';
import 'rpc_http_metrics.dart';
import 'rpc_http_options.dart';
import 'rpc_http_server.dart';
import 'rpc_http_upgrade_handler.dart';
import 'rpc_observer.dart';
import 'server/exchange_handler.dart';
import 'server/http_exchange.dart';
import 'server/observed_endpoints.dart';
import 'server/request_reader.dart';
import 'server/request_tracker.dart';
import 'server/route_labels.dart';

const int _defaultMaxRequestBodyBytes = 1024 * 1024;
const int _unlimitedNativeBodyBytes = 0x7fffffffffffffff;

/// The keep-alive idle timeout when [RpcHttpServerOptions.idleTimeout] is null.
const Duration _defaultIdleTimeout = Duration(seconds: 30);

/// An app's procedures, routes and policies, ready to serve over HTTP or to
/// call in-process.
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
       middleware = List.unmodifiable(middleware),
       _requests = RequestTracker(
         maxRequests: maxConcurrentRequests,
         maxStreams: serverOptions.maxConcurrentStreams,
       ) {
    _checkLimits();
    _metrics = metrics == null ? null : RpcHttpMetricsCollector();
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
      maxRpcBatchSize: serverOptions.maxRpcBatchSize,
    );
    handler = rpcHttpHandlerWith(dispatch, this.middleware);
    // Without middleware, requests skip the Future the handler returns.
    _exchanges = ExchangeHandler(
      dispatch: this.middleware.isEmpty ? dispatch : handler,
      restRoutes: this.restRoutes,
      routeLabels: RouteLabels(
        this.restRoutes,
        knownPaths: [
          openApiPath,
          docsPath,
          ?health?.path,
          ?health?.readinessPath,
          ?health?.livenessPath,
          ?metrics?.path,
          for (final handler in this.upgradeHandlers)
            if (handler case final RpcHttpEndpointDescriptor endpoint)
              endpoint.endpointPath,
        ],
      ),
      requests: _requests,
      reader: RequestReader(
        maxHeadBytes: serverOptions.maxHeaderBytes,
        maxBodyBytes: maxRequestBodyBytes,
        bodyTimeout: serverOptions.bodyTimeout,
        bodyIdleTimeout: requestBodyIdleTimeout,
      ),
      options: serverOptions,
      upgradeHandlers: this.upgradeHandlers,
      callBindings: _callBindings,
      contextFactory: contextFactory,
      isHealthProbe: _isHealthProbe,
      metrics: _metrics,
      observer: observer,
    );
  }

  /// Whether [request] is a `GET` or `HEAD` without a body of one of the [health] paths.
  bool _isHealthProbe(HttpRequest request) {
    final health = this.health;
    if (health == null ||
        (request.method != 'GET' && request.method != 'HEAD') ||
        RequestReader.hasBody(request)) {
      return false;
    }
    final String path;
    try {
      path = normalizePath(request.uri.path);
    } on FormatException {
      return false;
    }
    return [
      health.path,
      ?health.livenessPath,
      ?health.readinessPath,
    ].any((probe) => normalizePath(probe) == path);
  }

  void _checkLimits() {
    for (final value in [
      maxRequestBodyBytes,
      maxConcurrentRequests,
      serverOptions.maxConcurrentStreams,
      serverOptions.maxHeaderBytes,
      serverOptions.maxRpcBatchSize,
    ]) {
      if (value != null && value <= 0) {
        throw ArgumentError('HTTP limits must be positive.');
      }
    }
    for (final timeout in [
      requestBodyIdleTimeout,
      serverOptions.bodyTimeout,
      serverOptions.handlerTimeout,
      health?.checkTimeout,
    ]) {
      if (timeout != null && timeout <= Duration.zero) {
        throw ArgumentError('HTTP deadlines must be positive.');
      }
    }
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

  /// The most requests whose handler may run at once; more get
  /// `503 UNAVAILABLE`. Null means no limit.
  ///
  /// A request counts until its handler ends, even when its client left or
  /// [RpcHttpServerOptions.handlerTimeout] passed, so handlers should watch
  /// `context.cancellation`. Streamed responses and WebSocket connections
  /// stay open for long and count against
  /// [RpcHttpServerOptions.maxConcurrentStreams] instead. `GET` requests to
  /// the [health] paths are never refused by this limit.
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
  late final RpcHttpMetricsCollector? _metrics;
  late final ExchangeHandler _exchanges;
  final RequestTracker _requests;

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
    Duration gracePeriod = defaultGracePeriod,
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
    if (!_requests.isAccepting) {
      throw StateError(
        'This app has been shut down. Create another app to listen again.',
      );
    }
    if (_server != null || _listenPending) {
      throw StateError('This app is already listening.');
    }
    _listenPending = true;
    final listenAttempt = Completer<void>();
    _listenAttempt = listenAttempt.future;
    try {
      final server = await _bind(port, address, shared, tls);
      if (!_requests.isAccepting) {
        await server.close(force: true);
        throw StateError('This app was closed while it was starting.');
      }
      final observed = describeServer(
        server.address,
        server.port,
        secure: tls != null,
        descriptors: upgradeHandlers.whereType<RpcHttpEndpointDescriptor>(),
        paths: {
          if (docsHtml != null) 'docs': docsPath,
          if (openApiDocument != null) 'openapi': openApiPath,
          'health': ?health?.path,
          'metrics': ?metrics?.path,
        },
      );
      final rpcServer = createRpcHttpServer(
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

  Future<HttpServer> _bind(
    int port,
    Object address,
    bool shared,
    RpcHttpTls? tls,
  ) {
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
    return tls == null
        ? RustHttpServer.bind(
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
        : RustHttpServer.bindSecure(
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
  }

  void _notifyObserver(void Function(RpcObserver observer) event) {
    final observer = this.observer;
    if (observer == null) return;
    callHook(() => event(observer), _metrics);
  }

  Future<void> _serve(HttpServer server) async {
    try {
      await for (final request in server) {
        unawaited(_exchanges.handle(request));
      }
    } on SocketException {
      // Server socket errors have no request context; request errors are handled below.
    }
  }
}
