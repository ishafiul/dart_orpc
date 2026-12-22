import 'dart:async';
import 'dart:convert';

import 'package:dart_orpc_core/dart_orpc_core.dart';

import 'endpoints/call_pipeline.dart';
import 'endpoints/docs_endpoint.dart';
import 'endpoints/endpoint_options.dart';
import 'endpoints/health_endpoint.dart';
import 'endpoints/http_rpc_invoker.dart';
import 'endpoints/metrics_endpoint.dart';
import 'endpoints/multipart_inputs.dart';
import 'endpoints/request_context.dart';
import 'endpoints/rest_endpoint.dart';
import 'endpoints/rpc_endpoint.dart';
import 'endpoints/static_endpoint.dart';
import 'message/json_response.dart';
import 'message/rpc_http_request.dart';
import 'message/rpc_http_response.dart';
import 'routing/request_path.dart';
import 'routing/rest_route_registry.dart';
import 'rpc_http_metrics.dart';

typedef RpcHttpHandler = Future<RpcHttpResponse> Function(
  RpcHttpRequest request,
);
typedef RpcHttpMiddleware = RpcHttpHandler Function(RpcHttpHandler next);

/// An [RpcHttpHandler] that answers without a Future when it can. Not
/// exported: the HTTP app calls it directly to skip a microtask per request.
typedef RpcHttpDispatch = FutureOr<RpcHttpResponse> Function(
  RpcHttpRequest request,
);

/// Creates a handler with string JSON bodies by default. [encodeJsonToBytes]
/// opts into UTF-8 bodies for successful RPC/REST calls and OpenAPI output.
/// [RpcHttpApp] and generated `buildRpcApp()` helpers enable it by default.
/// [openApiDocument] is serialized once at construction as a startup snapshot.
/// Disabling [sseFlushEachChunk] trades immediate SSE delivery for buffering.
/// [maxRpcBatchSize] is [RpcHttpServerOptions.maxRpcBatchSize].
RpcHttpHandler createRpcHttpHandler({
  required RpcProcedureRegistry procedures,
  RestRouteRegistry? restRoutes,
  JsonObject? openApiDocument,
  String openApiPath = '/openapi.json',
  String? docsHtml,
  String docsPath = '/docs',
  RpcHttpBasicAuth? docsBasicAuth,
  RpcHttpStaticOptions? staticAssets,
  RpcHttpHealthOptions? health,
  RpcHttpMetricsOptions? metrics,
  RpcHttpMetricsCollector? metricsCollector,
  bool Function()? isReady,
  RpcContextBindings bindings = const RpcContextBindings.empty(),
  RpcContextFactory? contextFactory,
  Duration sseHeartbeatInterval = const Duration(seconds: 15),
  bool sseFlushEachChunk = true,
  bool encodeJsonToBytes = false,
  Iterable<RpcHttpMiddleware> middleware = const [],
  RpcErrorMapper? mapError,
  DtoSchemaRegistry? dtoSchemas,
  int? maxRpcBatchSize,
}) => rpcHttpHandlerWith(
  createRpcHttpDispatch(
    procedures: procedures,
    dtoSchemas: dtoSchemas,
    restRoutes: restRoutes,
    openApiDocument: openApiDocument,
    openApiPath: openApiPath,
    docsHtml: docsHtml,
    docsPath: docsPath,
    docsBasicAuth: docsBasicAuth,
    staticAssets: staticAssets,
    health: health,
    metrics: metrics,
    metricsCollector: metricsCollector,
    isReady: isReady,
    bindings: bindings,
    contextFactory: contextFactory,
    sseHeartbeatInterval: sseHeartbeatInterval,
    sseFlushEachChunk: sseFlushEachChunk,
    encodeJsonToBytes: encodeJsonToBytes,
    mapError: mapError,
    maxRpcBatchSize: maxRpcBatchSize,
  ),
  middleware,
);

/// [dispatch] as an [RpcHttpHandler] that always returns a Future (a
/// synchronous error becomes a failed one), wrapped in [middleware].
/// Not exported.
RpcHttpHandler rpcHttpHandlerWith(
  RpcHttpDispatch dispatch,
  Iterable<RpcHttpMiddleware> middleware,
) {
  Future<RpcHttpResponse> handler(RpcHttpRequest request) {
    try {
      final response = dispatch(request);
      return response is Future<RpcHttpResponse>
          ? response
          : Future.value(response);
    } catch (error, stack) {
      return Future.error(error, stack);
    }
  }

  return _applyMiddleware(handler, middleware);
}

/// The handler [createRpcHttpHandler] builds, without middleware, answering
/// without a Future when nothing in the request waits. Not exported.
RpcHttpDispatch createRpcHttpDispatch({
  required RpcProcedureRegistry procedures,
  RestRouteRegistry? restRoutes,
  JsonObject? openApiDocument,
  String openApiPath = '/openapi.json',
  String? docsHtml,
  String docsPath = '/docs',
  RpcHttpBasicAuth? docsBasicAuth,
  RpcHttpStaticOptions? staticAssets,
  RpcHttpHealthOptions? health,
  RpcHttpMetricsOptions? metrics,
  RpcHttpMetricsCollector? metricsCollector,
  bool Function()? isReady,
  RpcContextBindings bindings = const RpcContextBindings.empty(),
  RpcContextFactory? contextFactory,
  Duration sseHeartbeatInterval = const Duration(seconds: 15),
  bool sseFlushEachChunk = true,
  bool encodeJsonToBytes = false,
  RpcErrorMapper? mapError,
  DtoSchemaRegistry? dtoSchemas,
  int? maxRpcBatchSize,
}) {
  final routes = restRoutes ?? RestRouteRegistry(const []);
  for (final route in routes.routes) {
    if (isReservedRpcPath(route.path)) {
      throw ArgumentError.value(
        route.path,
        'restRoutes',
        'REST routes cannot use /rpc or the paths under it, which serve RPC '
            'calls',
      );
    }
  }
  // Handlers reach other procedures with `context.invoke`.
  if (bindings.get(rpcInvokerKey) == null) {
    bindings = bindings.withValue(
      rpcInvokerKey,
      createHttpRpcInvoker(procedures, mapError: mapError),
    );
  }
  final Object Function(Object?) encodeJson = encodeJsonToBytes
      ? encodeJsonBytes
      : jsonEncode;
  final pipeline = CallPipeline(
    bindings: bindings,
    contextFactory: contextFactory,
    multipartInputs: MultipartInputs(dtoSchemas),
    encodeJson: encodeJson,
    mapError: mapError,
    sseHeartbeatInterval: sseHeartbeatInterval,
    sseFlushEachChunk: sseFlushEachChunk,
  );
  return _Dispatcher(
    rpc: RpcEndpoint(procedures, pipeline, maxBatchSize: maxRpcBatchSize),
    rest: RestEndpoint(routes, pipeline),
    docs: DocsEndpoint(
      openApiPath: openApiPath,
      openApiDocument: openApiDocument == null
          ? null
          : encodeJson(openApiDocument),
      docsPath: docsPath,
      docsHtml: docsHtml,
      basicAuth: docsBasicAuth,
    ),
    health: health == null ? null : HealthEndpoint(health, isReady: isReady),
    metrics: metrics == null
        ? null
        : MetricsEndpoint(metrics, metricsCollector),
    staticAssets: staticAssets == null ? null : StaticEndpoint(staticAssets),
  ).dispatch;
}

/// Offers each request to the endpoints in turn: health, metrics and docs
/// at their own paths, then RPC, REST routes and static files.
final class _Dispatcher {
  const _Dispatcher({
    required this.rpc,
    required this.rest,
    required this.docs,
    required this.health,
    required this.metrics,
    required this.staticAssets,
  });

  final RpcEndpoint rpc;
  final RestEndpoint rest;
  final DocsEndpoint docs;
  final HealthEndpoint? health;
  final MetricsEndpoint? metrics;
  final StaticEndpoint? staticAssets;

  FutureOr<RpcHttpResponse> dispatch(RpcHttpRequest request) {
    final path = normalizePath(request.path);
    // The credentials of the docs come first, whatever else has their path.
    return docs.unauthorized(request, path: path) ??
        health?.handle(request, path: path) ??
        metrics?.handle(request, path: path) ??
        docs.handle(request, path: path) ??
        (isRpcPath(path)
            ? rpc.handle(request, path: path)
            : rest.handle(request, path: path) ??
                  staticAssets?.handle(request, path: path) ??
                  notFoundResponse);
  }
}

RpcHttpHandler _applyMiddleware(
  RpcHttpHandler handler,
  Iterable<RpcHttpMiddleware> middleware,
) {
  final pipeline = middleware.toList(growable: false);
  var current = handler;
  for (final layer in pipeline.reversed) {
    current = layer(current);
  }
  return current;
}
