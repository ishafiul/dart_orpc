// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// **************************************************************************
// RpcModuleGenerator
// **************************************************************************

// ignore_for_file: unnecessary_import

export 'package:dart_orpc_benchmark/benchmark_app.dart';

import 'package:dart_orpc/dart_orpc.dart';
import 'package:dart_orpc_benchmark/benchmark_app.dart';

/// Replacements for the providers of an app built from
/// [BenchmarkModule], for tests.
///
/// Each field that is set replaces that provider for everything
/// that depends on it. The app does not build, initialize or
/// dispose a replacement: whoever passes it owns it.
final class BenchmarkModuleOverrides {
  const BenchmarkModuleOverrides({this.benchmarkService});

  final BenchmarkService? benchmarkService;
}

class _$BenchmarkModuleContainer {
  _$BenchmarkModuleContainer(
    this._scope, {
    required this.benchmarkService,
    required this.benchmarkController,
  });

  final RpcProviderScope _scope;

  final BenchmarkService benchmarkService;

  final BenchmarkController benchmarkController;

  /// Disposes what the container built, in reverse build order.
  Future<void> dispose() => _scope.dispose();
}

Future<_$BenchmarkModuleContainer> _$createBenchmarkModuleContainer({
  BenchmarkModuleOverrides overrides = const BenchmarkModuleOverrides(),
}) => RpcProviderScope.build((scope) async {
  final benchmarkService =
      overrides.benchmarkService ?? await scope.own(BenchmarkService());
  final benchmarkController = await scope.own(
    BenchmarkController(benchmarkService),
  );
  return _$BenchmarkModuleContainer(
    scope,
    benchmarkService: benchmarkService,
    benchmarkController: benchmarkController,
  );
});

RpcProcedureRegistry _$createBenchmarkModuleProcedureRegistryFromContainer(
  _$BenchmarkModuleContainer container,
) {
  final metadataRegistry = _$benchmarkModuleProcedureMetadata;
  return RpcProcedureRegistry([
    RpcUnaryProcedure<CatalogQueryDto, CatalogResponseDto>(
      method: 'benchmark.catalog',
      decodeInput: (rawInput) => decodeRpcInputWithLuthor<CatalogQueryDto>(
        rawInput: rawInput,
        method: 'benchmark.catalog',
        validate: $CatalogQueryDtoValidate,
      ),
      encodeOutput: (output) => output.toJson(),
      metadata: metadataRegistry['benchmark.catalog']!,

      handler: (context, input) => container.benchmarkController.catalog(input),
    ),
    RpcUnaryProcedure<CheckoutInputDto, CheckoutResponseDto>(
      method: 'benchmark.checkout',
      decodeInput: (rawInput) => decodeRpcInputWithLuthor<CheckoutInputDto>(
        rawInput: rawInput,
        method: 'benchmark.checkout',
        validate: $CheckoutInputDtoValidate,
      ),
      encodeOutput: (output) => output.toJson(),
      metadata: metadataRegistry['benchmark.checkout']!,

      handler: (context, input) =>
          container.benchmarkController.checkout(input),
    ),
    RpcUnaryProcedure<EchoInputDto, EchoResponseDto>(
      method: 'benchmark.echo',
      decodeInput: (rawInput) => decodeRpcInputWithLuthor<EchoInputDto>(
        rawInput: rawInput,
        method: 'benchmark.echo',
        validate: $EchoInputDtoValidate,
      ),
      encodeOutput: (output) => output.toJson(),
      metadata: metadataRegistry['benchmark.echo']!,

      handler: (context, input) => container.benchmarkController.echo(input),
    ),
  ]);
}

/// Builds the providers and returns the procedures; nothing disposes
/// the providers. Use `buildRpcApp`, whose `close` does, to manage them.
Future<RpcProcedureRegistry> _$createBenchmarkModuleProcedureRegistry({
  BenchmarkModuleOverrides overrides = const BenchmarkModuleOverrides(),
}) async => _$createBenchmarkModuleProcedureRegistryFromContainer(
  await _$createBenchmarkModuleContainer(overrides: overrides),
);

Future<RpcProcedureRegistry> dartOrpcCreateBenchmarkModuleProcedureRegistry({
  BenchmarkModuleOverrides overrides = const BenchmarkModuleOverrides(),
}) => _$createBenchmarkModuleProcedureRegistry(overrides: overrides);

Future<
  ({
    RpcProcedureRegistry procedures,
    RestRouteRegistry restRoutes,
    Future<void> Function() dispose,
  })
>
_$createBenchmarkModuleRuntime({
  BenchmarkModuleOverrides overrides = const BenchmarkModuleOverrides(),
}) async {
  final container = await _$createBenchmarkModuleContainer(
    overrides: overrides,
  );
  return (
    procedures: _$createBenchmarkModuleProcedureRegistryFromContainer(
      container,
    ),
    restRoutes: _$createBenchmarkModuleRestRouteRegistryFromContainer(
      container,
    ),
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
dartOrpcCreateBenchmarkModuleRuntime({
  BenchmarkModuleOverrides overrides = const BenchmarkModuleOverrides(),
}) => _$createBenchmarkModuleRuntime(overrides: overrides);

RestRouteRegistry _$createBenchmarkModuleRestRouteRegistryFromContainer(
  _$BenchmarkModuleContainer container,
) {
  final metadataRegistry = _$benchmarkModuleProcedureMetadata;
  return RestRouteRegistry([
    RestUnaryRoute(
      method: 'GET',
      path: '/catalog',
      handler: (context, request, pathParameters) {
        final rawInput = <String, Object?>{};
        rawInput['category'] = decodeRestValue(
          rawValue: request.queryParameters['category'],
          codec: RestValueCodec.string,
          source: 'query parameter',
          name: 'category',
          route: 'GET /catalog',
        );
        rawInput['page'] = decodeRestValue(
          rawValue: request.queryParameters['page'],
          codec: RestValueCodec.integer,
          source: 'query parameter',
          name: 'page',
          route: 'GET /catalog',
        );
        rawInput['limit'] = decodeRestValue(
          rawValue: request.queryParameters['limit'],
          codec: RestValueCodec.integer,
          source: 'query parameter',
          name: 'limit',
          route: 'GET /catalog',
        );
        final input = ((rawInput) => decodeRpcInputWithLuthor<CatalogQueryDto>(
          rawInput: rawInput,
          method: 'benchmark.catalog',
          validate: $CatalogQueryDtoValidate,
        ))(rawInput);
        final output = container.benchmarkController.catalog(input);
        return output.toJson();
      },
      metadata: metadataRegistry['benchmark.catalog']!,
    ),
    RestUnaryRoute(
      method: 'POST',
      path: '/checkout',
      handler: (context, request, pathParameters) {
        final rawInput = decodeRestRpcInputBody(
          request,
          route: 'POST /checkout',
          parameterName: 'input',
        );
        final input = ((rawInput) => decodeRpcInputWithLuthor<CheckoutInputDto>(
          rawInput: rawInput,
          method: 'benchmark.checkout',
          validate: $CheckoutInputDtoValidate,
        ))(rawInput);
        final output = container.benchmarkController.checkout(input);
        return output.toJson();
      },
      metadata: metadataRegistry['benchmark.checkout']!,
    ),
  ]);
}

/// Builds the providers and returns the REST routes; nothing disposes
/// the providers. Use `buildRpcApp`, whose `close` does, to manage them.
Future<RestRouteRegistry> _$createBenchmarkModuleRestRouteRegistry({
  BenchmarkModuleOverrides overrides = const BenchmarkModuleOverrides(),
}) async => _$createBenchmarkModuleRestRouteRegistryFromContainer(
  await _$createBenchmarkModuleContainer(overrides: overrides),
);

Future<RestRouteRegistry> dartOrpcCreateBenchmarkModuleRestRouteRegistry({
  BenchmarkModuleOverrides overrides = const BenchmarkModuleOverrides(),
}) => _$createBenchmarkModuleRestRouteRegistry(overrides: overrides);

final ProcedureMetadataRegistry _$benchmarkModuleProcedureMetadata =
    ProcedureMetadataRegistry([
      const ProcedureMetadata(
        rpcMethod: 'benchmark.catalog',
        controllerNamespace: 'benchmark',
        methodName: 'catalog',
        path: RestProcedureMetadata(method: 'GET', path: '/catalog'),
        inputTypeCode: 'CatalogQueryDto',
        outputTypeCode: 'CatalogResponseDto',
        description: 'Return a filtered page of catalog items.',
        tags: ['benchmark'],
        parameters: [
          ProcedureParameterMetadata(
            parameterName: 'category',
            wireName: 'category',
            source: ProcedureParameterSourceKind.query,
            typeCode: 'String',
          ),
          ProcedureParameterMetadata(
            parameterName: 'page',
            wireName: 'page',
            source: ProcedureParameterSourceKind.query,
            typeCode: 'int',
          ),
          ProcedureParameterMetadata(
            parameterName: 'limit',
            wireName: 'limit',
            source: ProcedureParameterSourceKind.query,
            typeCode: 'int',
          ),
        ],
      ),
      const ProcedureMetadata(
        rpcMethod: 'benchmark.checkout',
        controllerNamespace: 'benchmark',
        methodName: 'checkout',
        path: RestProcedureMetadata(method: 'POST', path: '/checkout'),
        inputTypeCode: 'CheckoutInputDto',
        outputTypeCode: 'CheckoutResponseDto',
        description: 'Validate and calculate a checkout.',
        tags: ['benchmark'],
        parameters: [
          ProcedureParameterMetadata(
            parameterName: 'input',
            wireName: 'input',
            source: ProcedureParameterSourceKind.body,
            typeCode: 'CheckoutInputDto',
          ),
        ],
      ),
      const ProcedureMetadata(
        rpcMethod: 'benchmark.echo',
        controllerNamespace: 'benchmark',
        methodName: 'echo',
        inputTypeCode: 'EchoInputDto',
        outputTypeCode: 'EchoResponseDto',
        parameters: [
          ProcedureParameterMetadata(
            parameterName: 'input',
            wireName: 'input',
            source: ProcedureParameterSourceKind.rpcInput,
            typeCode: 'EchoInputDto',
          ),
        ],
      ),
    ]);

ProcedureMetadataRegistry _$createBenchmarkModuleProcedureMetadataRegistry() =>
    _$benchmarkModuleProcedureMetadata;

ProcedureMetadataRegistry
dartOrpcCreateBenchmarkModuleProcedureMetadataRegistry() =>
    _$createBenchmarkModuleProcedureMetadataRegistry();

JsonObject _$createBenchmarkModuleOpenApiDocument({
  OpenApiDocumentOptions? options,
}) {
  final effectiveOptions = options ?? const OpenApiDocumentOptions();
  return createOpenApiDocument(
    title: effectiveOptions.title ?? 'Benchmark API',
    version: effectiveOptions.version,
    description: effectiveOptions.description,
    servers: effectiveOptions.servers,
    procedures: _$createBenchmarkModuleProcedureMetadataRegistry(),
    schemas: _$createBenchmarkModuleDtoSchemaRegistry(),
  );
}

JsonObject dartOrpcCreateBenchmarkModuleOpenApiDocument({
  OpenApiDocumentOptions? options,
}) => _$createBenchmarkModuleOpenApiDocument(options: options);

Future<RpcHttpApp> _$buildBenchmarkModuleRpcApp({
  BenchmarkModuleOverrides overrides = const BenchmarkModuleOverrides(),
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
  final effectiveOpenApiTitle = effectiveOpenApi.title ?? 'Benchmark API';
  final effectiveOpenApiPath = effectiveDocs.openApiPath;
  final container = await _$createBenchmarkModuleContainer(
    overrides: overrides,
  );
  final procedures = _$createBenchmarkModuleProcedureRegistryFromContainer(
    container,
  );
  final restRoutes = _$createBenchmarkModuleRestRouteRegistryFromContainer(
    container,
  );
  return RpcHttpApp(
    procedures: procedures,
    restRoutes: restRoutes,
    onClose: container.dispose,
    openApiDocument: _$createBenchmarkModuleOpenApiDocument(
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

Future<RpcHttpApp> dartOrpcBuildBenchmarkModuleRpcApp({
  BenchmarkModuleOverrides overrides = const BenchmarkModuleOverrides(),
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
}) => _$buildBenchmarkModuleRpcApp(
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

DtoSchemaRegistry _$createBenchmarkModuleLocalDtoSchemaRegistry() {
  return DtoSchemaRegistry(const [
    DtoSchemaMetadata(
      name: 'CatalogQueryDto',
      fields: [
        DtoFieldMetadata(
          wireName: 'category',
          type: DtoStringType(),
          constraints: DtoFieldConstraints(min: 1),
        ),
        DtoFieldMetadata(
          wireName: 'page',
          type: DtoIntegerType(),
          constraints: DtoFieldConstraints(min: 1),
        ),
        DtoFieldMetadata(
          wireName: 'limit',
          type: DtoIntegerType(),
          constraints: DtoFieldConstraints(min: 1, max: 100),
        ),
      ],
    ),
    DtoSchemaMetadata(
      name: 'CheckoutCustomerDto',
      fields: [
        DtoFieldMetadata(
          wireName: 'id',
          type: DtoStringType(),
          constraints: DtoFieldConstraints(min: 1),
        ),
      ],
    ),
    DtoSchemaMetadata(
      name: 'CheckoutInputDto',
      fields: [
        DtoFieldMetadata(
          wireName: 'customer',
          type: DtoObjectType('CheckoutCustomerDto'),
        ),
        DtoFieldMetadata(
          wireName: 'currency',
          type: DtoStringType(),
          constraints: DtoFieldConstraints(min: 1),
        ),
        DtoFieldMetadata(
          wireName: 'items',
          type: DtoListType(DtoObjectType('CheckoutItemDto')),
          customValidation: true,
        ),
        DtoFieldMetadata(
          wireName: 'coupon',
          type: DtoStringType(),
          nullable: true,
          required: false,
        ),
        DtoFieldMetadata(
          wireName: 'shippingAddress',
          type: DtoMapType(DtoAnyType(), valueNullable: true),
          required: false,
        ),
      ],
    ),
    DtoSchemaMetadata(
      name: 'CheckoutItemDto',
      fields: [
        DtoFieldMetadata(
          wireName: 'sku',
          type: DtoStringType(),
          constraints: DtoFieldConstraints(min: 1),
        ),
        DtoFieldMetadata(
          wireName: 'quantity',
          type: DtoIntegerType(),
          constraints: DtoFieldConstraints(min: 1),
        ),
        DtoFieldMetadata(
          wireName: 'unitPriceCents',
          type: DtoIntegerType(),
          constraints: DtoFieldConstraints(min: 1),
        ),
      ],
    ),
  ]);
}

DtoSchemaRegistry dartOrpcCreateBenchmarkModuleLocalDtoSchemaRegistry() =>
    _$createBenchmarkModuleLocalDtoSchemaRegistry();

DtoSchemaRegistry _$createBenchmarkModuleDtoSchemaRegistry() {
  return DtoSchemaRegistry([
    ..._$createBenchmarkModuleLocalDtoSchemaRegistry().schemas,
  ]);
}

DtoSchemaRegistry dartOrpcCreateBenchmarkModuleDtoSchemaRegistry() =>
    _$createBenchmarkModuleDtoSchemaRegistry();

class BenchmarkClientRoot {
  BenchmarkClientRoot({required RpcClientTransports transports})
    : _transports = transports;

  final RpcClientTransports _transports;

  late final benchmark = BenchmarkClient(_transports);
}

class BenchmarkClient {
  BenchmarkClient(this._transports);

  final RpcClientTransports _transports;

  Future<CatalogResponseDto> catalog(CatalogQueryDto input) {
    return RpcCaller(_transports.requireUnary('benchmark.catalog'))
        .call<CatalogResponseDto>(
          method: 'benchmark.catalog',
          input: input.toJson(),
          options: null,
          decode: (json) => CatalogResponseDto.fromJson(
            Map<String, dynamic>.from(
              expectJsonObject(
                json,
                context: 'RPC response for "benchmark.catalog"',
              ),
            ),
          ),
        );
  }

  Future<CheckoutResponseDto> checkout(CheckoutInputDto input) {
    return RpcCaller(_transports.requireUnary('benchmark.checkout'))
        .call<CheckoutResponseDto>(
          method: 'benchmark.checkout',
          input: input.toJson(),
          options: null,
          decode: (json) => CheckoutResponseDto.fromJson(
            Map<String, dynamic>.from(
              expectJsonObject(
                json,
                context: 'RPC response for "benchmark.checkout"',
              ),
            ),
          ),
        );
  }

  Future<EchoResponseDto> echo(EchoInputDto input) {
    return RpcCaller(
      _transports.requireUnary('benchmark.echo'),
    ).call<EchoResponseDto>(
      method: 'benchmark.echo',
      input: input.toJson(),
      options: null,
      decode: (json) => EchoResponseDto.fromJson(
        Map<String, dynamic>.from(
          expectJsonObject(json, context: 'RPC response for "benchmark.echo"'),
        ),
      ),
    );
  }
}

extension DartOrpcBenchmarkModuleGenerated on BenchmarkModule {
  Future<RpcProcedureRegistry> procedureRegistry({
    BenchmarkModuleOverrides overrides = const BenchmarkModuleOverrides(),
  }) => dartOrpcCreateBenchmarkModuleProcedureRegistry(overrides: overrides);
  Future<RestRouteRegistry> restRouteRegistry({
    BenchmarkModuleOverrides overrides = const BenchmarkModuleOverrides(),
  }) => dartOrpcCreateBenchmarkModuleRestRouteRegistry(overrides: overrides);
  ProcedureMetadataRegistry procedureMetadata() =>
      dartOrpcCreateBenchmarkModuleProcedureMetadataRegistry();
  DtoSchemaRegistry dtoSchemaRegistry() =>
      dartOrpcCreateBenchmarkModuleDtoSchemaRegistry();
  JsonObject openApiDocument({OpenApiDocumentOptions? options}) =>
      dartOrpcCreateBenchmarkModuleOpenApiDocument(options: options);
  Future<RpcHttpApp> buildRpcApp({
    BenchmarkModuleOverrides overrides = const BenchmarkModuleOverrides(),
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
  }) => dartOrpcBuildBenchmarkModuleRpcApp(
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
  BenchmarkClientRoot createClient({required RpcClientTransports transports}) =>
      BenchmarkClientRoot(transports: transports);
}
