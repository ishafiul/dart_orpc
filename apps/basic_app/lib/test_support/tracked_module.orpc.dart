// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// **************************************************************************
// RpcModuleGenerator
// **************************************************************************

// ignore_for_file: unnecessary_import

export 'package:basic_app/test_support/tracked_module.dart';

import 'package:basic_app/test_support/tracked_module.dart';
import 'package:dart_orpc/dart_orpc.dart';

/// Replacements for the providers of an app built from
/// [TrackedModule], for tests.
///
/// Each field that is set replaces that provider for everything
/// that depends on it. The app does not build, initialize or
/// dispose a replacement: whoever passes it owns it.
final class TrackedModuleOverrides {
  const TrackedModuleOverrides({
    this.trackingInterceptor,
    this.cacheInterceptor,
  });

  final TrackingInterceptor? trackingInterceptor;
  final CacheInterceptor? cacheInterceptor;
}

class _$TrackedModuleContainer {
  _$TrackedModuleContainer(
    this._scope, {
    required this.trackingInterceptor,
    required this.cacheInterceptor,
    required this.trackedController,
  });

  final RpcProviderScope _scope;

  final TrackingInterceptor trackingInterceptor;

  final CacheInterceptor cacheInterceptor;

  final TrackedController trackedController;

  /// Disposes what the container built, in reverse build order.
  Future<void> dispose() => _scope.dispose();
}

Future<_$TrackedModuleContainer> _$createTrackedModuleContainer({
  TrackedModuleOverrides overrides = const TrackedModuleOverrides(),
}) => RpcProviderScope.build((scope) async {
  final trackingInterceptor =
      overrides.trackingInterceptor ?? await scope.own(TrackingInterceptor());
  final cacheInterceptor =
      overrides.cacheInterceptor ?? await scope.own(CacheInterceptor());
  final trackedController = await scope.own(TrackedController());
  return _$TrackedModuleContainer(
    scope,
    trackingInterceptor: trackingInterceptor,
    cacheInterceptor: cacheInterceptor,
    trackedController: trackedController,
  );
});

RpcProcedureRegistry _$createTrackedModuleProcedureRegistryFromContainer(
  _$TrackedModuleContainer container,
) {
  final metadataRegistry = _$trackedModuleProcedureMetadata;
  return RpcProcedureRegistry([
    RpcUnaryProcedure<TrackedDto, int>(
      method: 'tracked.count',
      decodeInput: (rawInput) => decodeRpcInputWithLuthor<TrackedDto>(
        rawInput: rawInput,
        method: 'tracked.count',
        validate: $TrackedDtoValidate,
      ),
      encodeOutput: (output) => output,
      metadata: metadataRegistry['tracked.count']!,

      handler: (context, input) => runProcedureInterceptors<int>(
        [container.trackingInterceptor, container.cacheInterceptor],
        rpcContext: context,
        procedure: metadataRegistry['tracked.count']!,
        input: input,
        handler: (context) => container.trackedController.count(input),
      ),
    ),
    RpcUnaryProcedure<Null, String>(
      method: 'tracked.binding',
      decodeInput: (rawInput) =>
          expectNoRpcInput(rawInput, context: 'RPC method "tracked.binding"'),
      encodeOutput: (output) => output,
      metadata: metadataRegistry['tracked.binding']!,

      handler: (context, input) => runProcedureInterceptors<String>(
        [container.trackingInterceptor],
        rpcContext: context,
        procedure: metadataRegistry['tracked.binding']!,
        handler: (context) => container.trackedController.binding(context),
      ),
    ),
    RpcUnaryProcedure<Null, Null>(
      method: 'tracked.clear',
      decodeInput: (rawInput) =>
          expectNoRpcInput(rawInput, context: 'RPC method "tracked.clear"'),
      encodeOutput: (_) => null,
      metadata: metadataRegistry['tracked.clear']!,

      handler: (context, input) async {
        await runProcedureInterceptors<void>(
          [container.trackingInterceptor],
          rpcContext: context,
          procedure: metadataRegistry['tracked.clear']!,
          handler: (context) => container.trackedController.clear(),
        );
        return null;
      },
    ),
    RpcUnaryProcedure<Null, int>(
      method: 'tracked.fail',
      decodeInput: (rawInput) =>
          expectNoRpcInput(rawInput, context: 'RPC method "tracked.fail"'),
      encodeOutput: (output) => output,
      metadata: metadataRegistry['tracked.fail']!,

      handler: (context, input) => runProcedureInterceptors<int>(
        [container.trackingInterceptor],
        rpcContext: context,
        procedure: metadataRegistry['tracked.fail']!,
        handler: (context) => container.trackedController.fail(),
      ),
    ),
    RpcStreamProcedure<Null, String>(
      method: 'tracked.ticks',
      decodeInput: (rawInput) =>
          expectNoRpcInput(rawInput, context: 'RPC method "tracked.ticks"'),
      encodeOutput: (output) => output,
      metadata: metadataRegistry['tracked.ticks']!,

      handler: (context, input) => runProcedureStreamInterceptors<String>(
        [container.trackingInterceptor],
        rpcContext: context,
        procedure: metadataRegistry['tracked.ticks']!,
        handler: (context) => container.trackedController.ticks(context),
      ),
    ),
    RpcClientStreamProcedure<TrackedDto, int>(
      method: 'tracked.sum',
      decodeInput: (rawInput) => decodeRpcInputWithLuthor<TrackedDto>(
        rawInput: rawInput,
        method: 'tracked.sum',
        validate: $TrackedDtoValidate,
      ),
      encodeOutput: (output) => output,
      metadata: metadataRegistry['tracked.sum']!,

      handler: (context, input) => runProcedureInterceptors<int>(
        [container.trackingInterceptor],
        rpcContext: context,
        procedure: metadataRegistry['tracked.sum']!,
        handler: (context) => container.trackedController.sum(input),
      ),
    ),
    RpcBidiStreamProcedure<TrackedDto, int>(
      method: 'tracked.double',
      decodeInput: (rawInput) => decodeRpcInputWithLuthor<TrackedDto>(
        rawInput: rawInput,
        method: 'tracked.double',
        validate: $TrackedDtoValidate,
      ),
      encodeOutput: (output) => output,
      metadata: metadataRegistry['tracked.double']!,

      handler: (context, input) => runProcedureStreamInterceptors<int>(
        [container.trackingInterceptor],
        rpcContext: context,
        procedure: metadataRegistry['tracked.double']!,
        handler: (context) => container.trackedController.double(input),
      ),
    ),
  ]);
}

/// Builds the providers and returns the procedures; nothing disposes
/// the providers. Use `buildRpcApp`, whose `close` does, to manage them.
Future<RpcProcedureRegistry> _$createTrackedModuleProcedureRegistry({
  TrackedModuleOverrides overrides = const TrackedModuleOverrides(),
}) async => _$createTrackedModuleProcedureRegistryFromContainer(
  await _$createTrackedModuleContainer(overrides: overrides),
);

Future<RpcProcedureRegistry> dartOrpcCreateTrackedModuleProcedureRegistry({
  TrackedModuleOverrides overrides = const TrackedModuleOverrides(),
}) => _$createTrackedModuleProcedureRegistry(overrides: overrides);

Future<
  ({
    RpcProcedureRegistry procedures,
    RestRouteRegistry restRoutes,
    Future<void> Function() dispose,
  })
>
_$createTrackedModuleRuntime({
  TrackedModuleOverrides overrides = const TrackedModuleOverrides(),
}) async {
  final container = await _$createTrackedModuleContainer(overrides: overrides);
  return (
    procedures: _$createTrackedModuleProcedureRegistryFromContainer(container),
    restRoutes: _$createTrackedModuleRestRouteRegistryFromContainer(container),
    dispose: container.dispose,
  );
}

Future<
  ({
    RpcProcedureRegistry procedures,
    RestRouteRegistry restRoutes,
    Future<void> Function() dispose,
  })
>
dartOrpcCreateTrackedModuleRuntime({
  TrackedModuleOverrides overrides = const TrackedModuleOverrides(),
}) => _$createTrackedModuleRuntime(overrides: overrides);

RestRouteRegistry _$createTrackedModuleRestRouteRegistryFromContainer(
  _$TrackedModuleContainer container,
) {
  final metadataRegistry = _$trackedModuleProcedureMetadata;
  return RestRouteRegistry([
    RestUnaryRoute.withInput<TrackedDto>(
      method: 'POST',
      path: '/tracked/count',
      decodeInput: (request, pathParameters) {
        final rawInput = decodeRestRpcInputBody(
          request,
          route: 'POST /tracked/count',
          parameterName: 'input',
        );
        final input = ((rawInput) => decodeRpcInputWithLuthor<TrackedDto>(
          rawInput: rawInput,
          method: 'tracked.count',
          validate: $TrackedDtoValidate,
        ))(rawInput);
        return input;
      },
      handler: (context, request, pathParameters, input) async {
        final output = await runProcedureInterceptors<int>(
          [container.trackingInterceptor, container.cacheInterceptor],
          rpcContext: context,
          procedure: metadataRegistry['tracked.count']!,
          input: input,
          handler: (context) => container.trackedController.count(input),
        );
        return output;
      },
      metadata: metadataRegistry['tracked.count']!,
    ),
    RestUnaryRoute(
      method: 'GET',
      path: '/tracked/binding',
      handler: (context, request, pathParameters) async {
        final output = await runProcedureInterceptors<String>(
          [container.trackingInterceptor],
          rpcContext: context,
          procedure: metadataRegistry['tracked.binding']!,
          handler: (context) => container.trackedController.binding(context),
        );
        return output;
      },
      metadata: metadataRegistry['tracked.binding']!,
    ),
    RestUnaryRoute(
      method: 'GET',
      path: '/tracked/items/:id',
      handler: (context, request, pathParameters) async {
        final id = decodeRestValue(
          rawValue: pathParameters['id'],
          codec: RestValueCodec.integer,
          source: 'path parameter',
          name: 'id',
          route: 'GET /tracked/items/:id',
        );
        final output = await runProcedureInterceptors<int>(
          [container.trackingInterceptor],
          rpcContext: context,
          procedure: metadataRegistry['tracked.item']!,
          handler: (context) => container.trackedController.item(id),
        );
        return output;
      },
      metadata: metadataRegistry['tracked.item']!,
    ),
    RestStreamRoute(
      method: 'GET',
      path: '/tracked/ticks',
      handler: (context, request, pathParameters) {
        final output = runProcedureStreamInterceptors<String>(
          [container.trackingInterceptor],
          rpcContext: context,
          procedure: metadataRegistry['tracked.ticks']!,
          handler: (context) => container.trackedController.ticks(context),
        );
        return output.map((output) => output);
      },
      metadata: metadataRegistry['tracked.ticks']!,
    ),
  ]);
}

/// Builds the providers and returns the REST routes; nothing disposes
/// the providers. Use `buildRpcApp`, whose `close` does, to manage them.
Future<RestRouteRegistry> _$createTrackedModuleRestRouteRegistry({
  TrackedModuleOverrides overrides = const TrackedModuleOverrides(),
}) async => _$createTrackedModuleRestRouteRegistryFromContainer(
  await _$createTrackedModuleContainer(overrides: overrides),
);

Future<RestRouteRegistry> dartOrpcCreateTrackedModuleRestRouteRegistry({
  TrackedModuleOverrides overrides = const TrackedModuleOverrides(),
}) => _$createTrackedModuleRestRouteRegistry(overrides: overrides);

final ProcedureMetadataRegistry _$trackedModuleProcedureMetadata =
    ProcedureMetadataRegistry([
      const ProcedureMetadata(
        rpcMethod: 'tracked.count',
        controllerNamespace: 'tracked',
        methodName: 'count',
        path: RestProcedureMetadata(method: 'POST', path: '/tracked/count'),
        inputTypeCode: 'TrackedDto',
        outputTypeCode: 'int',
        customMetadata: [ProcedureCustomMetadata(key: 'cached', value: {})],
        parameters: [
          ProcedureParameterMetadata(
            parameterName: 'input',
            wireName: 'input',
            source: ProcedureParameterSourceKind.body,
            typeCode: 'TrackedDto',
          ),
        ],
      ),
      const ProcedureMetadata(
        rpcMethod: 'tracked.binding',
        controllerNamespace: 'tracked',
        methodName: 'binding',
        path: RestProcedureMetadata(method: 'GET', path: '/tracked/binding'),
        outputTypeCode: 'String',
      ),
      const ProcedureMetadata(
        rpcMethod: 'tracked.clear',
        controllerNamespace: 'tracked',
        methodName: 'clear',
        outputTypeCode: 'void',
      ),
      const ProcedureMetadata(
        rpcMethod: 'tracked.item',
        controllerNamespace: 'tracked',
        methodName: 'item',
        path: RestProcedureMetadata(method: 'GET', path: '/tracked/items/:id'),
        outputTypeCode: 'int',
        parameters: [
          ProcedureParameterMetadata(
            parameterName: 'id',
            wireName: 'id',
            source: ProcedureParameterSourceKind.path,
            typeCode: 'int',
          ),
        ],
      ),
      const ProcedureMetadata(
        rpcMethod: 'tracked.fail',
        controllerNamespace: 'tracked',
        methodName: 'fail',
        outputTypeCode: 'int',
      ),
      const ProcedureMetadata(
        rpcMethod: 'tracked.ticks',
        controllerNamespace: 'tracked',
        methodName: 'ticks',
        kind: RpcProcedureKind.serverStream,
        path: RestProcedureMetadata(
          method: 'GET',
          path: '/tracked/ticks',
          responseKind: RestResponseKind.sse,
        ),
        outputTypeCode: 'String',
      ),
      const ProcedureMetadata(
        rpcMethod: 'tracked.sum',
        controllerNamespace: 'tracked',
        methodName: 'sum',
        kind: RpcProcedureKind.clientStream,
        inputTypeCode: 'TrackedDto',
        outputTypeCode: 'int',
        parameters: [
          ProcedureParameterMetadata(
            parameterName: 'inputs',
            wireName: 'inputs',
            source: ProcedureParameterSourceKind.rpcInput,
            typeCode: 'Stream<TrackedDto>',
          ),
        ],
      ),
      const ProcedureMetadata(
        rpcMethod: 'tracked.double',
        controllerNamespace: 'tracked',
        methodName: 'double',
        kind: RpcProcedureKind.bidiStream,
        inputTypeCode: 'TrackedDto',
        outputTypeCode: 'int',
        parameters: [
          ProcedureParameterMetadata(
            parameterName: 'inputs',
            wireName: 'inputs',
            source: ProcedureParameterSourceKind.rpcInput,
            typeCode: 'Stream<TrackedDto>',
          ),
        ],
      ),
    ]);

ProcedureMetadataRegistry _$createTrackedModuleProcedureMetadataRegistry() =>
    _$trackedModuleProcedureMetadata;

ProcedureMetadataRegistry
dartOrpcCreateTrackedModuleProcedureMetadataRegistry() =>
    _$createTrackedModuleProcedureMetadataRegistry();

JsonObject _$createTrackedModuleOpenApiDocument({
  OpenApiDocumentOptions? options,
}) {
  final effectiveOptions = options ?? const OpenApiDocumentOptions();
  return createOpenApiDocument(
    title: effectiveOptions.title ?? 'Tracked API',
    version: effectiveOptions.version,
    description: effectiveOptions.description,
    servers: effectiveOptions.servers,
    procedures: _$createTrackedModuleProcedureMetadataRegistry(),
    schemas: _$createTrackedModuleDtoSchemaRegistry(),
    strictSchemas: effectiveOptions.strictSchemas,
  );
}

JsonObject dartOrpcCreateTrackedModuleOpenApiDocument({
  OpenApiDocumentOptions? options,
}) => _$createTrackedModuleOpenApiDocument(options: options);

Future<RpcHttpApp> _$buildTrackedModuleRpcApp({
  TrackedModuleOverrides overrides = const TrackedModuleOverrides(),
  OpenApiDocumentOptions? openApi,
  RpcHttpDocsOptions? docs,
  RpcHttpStaticOptions? staticAssets,
  RpcHttpHealthOptions? health,
  RpcHttpMetricsOptions? metrics,
  RpcWebSocketServerOptions? webSocket,
  RpcContextBindings bindings = const RpcContextBindings.empty(),
  RpcContextFactory? contextFactory,
  Duration sseHeartbeatInterval = const Duration(seconds: 15),
  bool sseFlushEachChunk = true,
  bool encodeJsonToBytes = true,
  int? maxConcurrentRequests,
  Duration? requestBodyIdleTimeout,
  RpcHttpServerOptions serverOptions = const RpcHttpServerOptions(),
  Iterable<RpcHttpMiddleware> middleware = const [],
  Iterable<RpcHttpRoute> routes = const [],
  RpcObserver? observer,
}) async {
  final effectiveOpenApi = openApi ?? const OpenApiDocumentOptions();
  final effectiveDocs = docs ?? const RpcHttpDocsOptions();
  final effectiveOpenApiTitle = effectiveOpenApi.title ?? 'Tracked API';
  final effectiveOpenApiPath = effectiveDocs.openApiPath;
  final container = await _$createTrackedModuleContainer(overrides: overrides);
  final procedures = _$createTrackedModuleProcedureRegistryFromContainer(
    container,
  );
  final restRoutes = _$createTrackedModuleRestRouteRegistryFromContainer(
    container,
  );
  return RpcHttpApp(
    procedures: procedures,
    restRoutes: restRoutes,
    onClose: container.dispose,
    openApiDocument: _$createTrackedModuleOpenApiDocument(
      options: effectiveOpenApi,
    ),
    openApiPath: effectiveOpenApiPath,
    docsHtml:
        effectiveDocs.html ??
        createScalarHtml(
          title: effectiveDocs.title ?? effectiveOpenApiTitle,
          openApiPath: effectiveOpenApiPath,
        ),
    docsPath: effectiveDocs.docsPath,
    docsBasicAuth: effectiveDocs.basicAuth,
    appMetadata: RpcAppMetadata(
      procedures: _$createTrackedModuleProcedureMetadataRegistry(),
      dtoSchemas: _$createTrackedModuleDtoSchemaRegistry(),
    ),
    staticAssets: staticAssets,
    health: health,
    metrics: metrics,
    bindings: bindings,
    contextFactory: contextFactory,
    sseHeartbeatInterval: sseHeartbeatInterval,
    sseFlushEachChunk: sseFlushEachChunk,
    encodeJsonToBytes: encodeJsonToBytes,
    maxConcurrentRequests: maxConcurrentRequests,
    requestBodyIdleTimeout: requestBodyIdleTimeout,
    serverOptions: serverOptions,
    middleware: middleware,
    routes: routes,
    observer: observer,
    upgradeHandlers: [
      if (webSocket != null)
        RpcWebSocketUpgradeHandler(
          procedures: procedures,
          options: webSocket,
          observer: observer,
        ),
    ],
  );
}

Future<RpcHttpApp> dartOrpcBuildTrackedModuleRpcApp({
  TrackedModuleOverrides overrides = const TrackedModuleOverrides(),
  OpenApiDocumentOptions? openApi,
  RpcHttpDocsOptions? docs,
  RpcHttpStaticOptions? staticAssets,
  RpcHttpHealthOptions? health,
  RpcHttpMetricsOptions? metrics,
  RpcWebSocketServerOptions? webSocket,
  RpcContextBindings bindings = const RpcContextBindings.empty(),
  RpcContextFactory? contextFactory,
  Duration sseHeartbeatInterval = const Duration(seconds: 15),
  bool sseFlushEachChunk = true,
  bool encodeJsonToBytes = true,
  int? maxConcurrentRequests,
  Duration? requestBodyIdleTimeout,
  RpcHttpServerOptions serverOptions = const RpcHttpServerOptions(),
  Iterable<RpcHttpMiddleware> middleware = const [],
  Iterable<RpcHttpRoute> routes = const [],
  RpcObserver? observer,
}) => _$buildTrackedModuleRpcApp(
  overrides: overrides,
  openApi: openApi,
  docs: docs,
  staticAssets: staticAssets,
  health: health,
  metrics: metrics,
  webSocket: webSocket,
  bindings: bindings,
  contextFactory: contextFactory,
  sseHeartbeatInterval: sseHeartbeatInterval,
  sseFlushEachChunk: sseFlushEachChunk,
  encodeJsonToBytes: encodeJsonToBytes,
  maxConcurrentRequests: maxConcurrentRequests,
  requestBodyIdleTimeout: requestBodyIdleTimeout,
  serverOptions: serverOptions,
  middleware: middleware,
  routes: routes,
  observer: observer,
);

DtoSchemaRegistry _$createTrackedModuleLocalDtoSchemaRegistry() {
  return DtoSchemaRegistry(const [
    DtoSchemaMetadata(
      name: 'TrackedDto',
      fields: [DtoFieldMetadata(wireName: 'value', type: DtoIntegerType())],
    ),
  ]);
}

DtoSchemaRegistry dartOrpcCreateTrackedModuleLocalDtoSchemaRegistry() =>
    _$createTrackedModuleLocalDtoSchemaRegistry();

DtoSchemaRegistry _$createTrackedModuleDtoSchemaRegistry() {
  return DtoSchemaRegistry([
    ..._$createTrackedModuleLocalDtoSchemaRegistry().schemas,
  ]);
}

DtoSchemaRegistry dartOrpcCreateTrackedModuleDtoSchemaRegistry() =>
    _$createTrackedModuleDtoSchemaRegistry();

class TrackedClientRoot {
  TrackedClientRoot({required RpcClientTransports transports})
    : _transports = transports;

  final RpcClientTransports _transports;

  late final tracked = TrackedClient(_transports);
}

class TrackedClient {
  TrackedClient(this._transports);

  final RpcClientTransports _transports;

  Future<int> count(TrackedDto input) {
    return RpcCaller(_transports.requireUnary('tracked.count')).call<int>(
      method: 'tracked.count',
      input: input.toJson(),
      options: null,
      decode: (json) => json as int,
    );
  }

  Future<String> binding() {
    return RpcCaller(_transports.requireUnary('tracked.binding')).call<String>(
      method: 'tracked.binding',
      options: null,
      decode: (json) => json as String,
    );
  }

  Future<void> clear() async {
    await RpcCaller(
      _transports.requireUnary('tracked.clear'),
    ).call<Null>(method: 'tracked.clear', options: null, decode: (_) => null);
  }

  Future<int> fail() {
    return RpcCaller(_transports.requireUnary('tracked.fail')).call<int>(
      method: 'tracked.fail',
      options: null,
      decode: (json) => json as int,
    );
  }

  Stream<String> ticks() {
    return RpcStreamCaller(_transports.requireStreaming('tracked.ticks'))
        .call<String>(
          method: 'tracked.ticks',
          options: null,
          decode: (json) => json as String,
        );
  }

  Future<int> sum(Stream<TrackedDto> inputs, {RpcCallOptions? options}) {
    return RpcInputStreamCaller(
      _transports.requireInputStreaming('tracked.sum'),
    ).clientStream<int>(
      method: 'tracked.sum',
      inputs: inputs.map((input) => input.toJson()),
      options: options,
      decode: (json) => json as int,
    );
  }

  Stream<int> double(Stream<TrackedDto> inputs, {RpcCallOptions? options}) {
    return RpcInputStreamCaller(
      _transports.requireInputStreaming('tracked.double'),
    ).bidiStream<int>(
      method: 'tracked.double',
      inputs: inputs.map((input) => input.toJson()),
      options: options,
      decode: (json) => json as int,
    );
  }
}

extension DartOrpcTrackedModuleGenerated on TrackedModule {
  Future<RpcProcedureRegistry> procedureRegistry({
    TrackedModuleOverrides overrides = const TrackedModuleOverrides(),
  }) => dartOrpcCreateTrackedModuleProcedureRegistry(overrides: overrides);
  Future<RestRouteRegistry> restRouteRegistry({
    TrackedModuleOverrides overrides = const TrackedModuleOverrides(),
  }) => dartOrpcCreateTrackedModuleRestRouteRegistry(overrides: overrides);
  ProcedureMetadataRegistry procedureMetadata() =>
      dartOrpcCreateTrackedModuleProcedureMetadataRegistry();
  DtoSchemaRegistry dtoSchemaRegistry() =>
      dartOrpcCreateTrackedModuleDtoSchemaRegistry();
  JsonObject openApiDocument({OpenApiDocumentOptions? options}) =>
      dartOrpcCreateTrackedModuleOpenApiDocument(options: options);
  Future<RpcHttpApp> buildRpcApp({
    TrackedModuleOverrides overrides = const TrackedModuleOverrides(),
    OpenApiDocumentOptions? openApi,
    RpcHttpDocsOptions? docs,
    RpcHttpStaticOptions? staticAssets,
    RpcHttpHealthOptions? health,
    RpcHttpMetricsOptions? metrics,
    RpcWebSocketServerOptions? webSocket,
    RpcContextBindings bindings = const RpcContextBindings.empty(),
    RpcContextFactory? contextFactory,
    Duration sseHeartbeatInterval = const Duration(seconds: 15),
    bool sseFlushEachChunk = true,
    bool encodeJsonToBytes = true,
    int? maxConcurrentRequests,
    Duration? requestBodyIdleTimeout,
    RpcHttpServerOptions serverOptions = const RpcHttpServerOptions(),
    Iterable<RpcHttpMiddleware> middleware = const [],
    Iterable<RpcHttpRoute> routes = const [],
    RpcObserver? observer,
  }) => dartOrpcBuildTrackedModuleRpcApp(
    overrides: overrides,
    openApi: openApi,
    docs: docs,
    staticAssets: staticAssets,
    health: health,
    metrics: metrics,
    webSocket: webSocket,
    bindings: bindings,
    contextFactory: contextFactory,
    sseHeartbeatInterval: sseHeartbeatInterval,
    sseFlushEachChunk: sseFlushEachChunk,
    encodeJsonToBytes: encodeJsonToBytes,
    maxConcurrentRequests: maxConcurrentRequests,
    requestBodyIdleTimeout: requestBodyIdleTimeout,
    serverOptions: serverOptions,
    middleware: middleware,
    routes: routes,
    observer: observer,
  );
  TrackedClientRoot createClient({required RpcClientTransports transports}) =>
      TrackedClientRoot(transports: transports);
}
