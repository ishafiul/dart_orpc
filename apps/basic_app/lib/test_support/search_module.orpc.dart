// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// **************************************************************************
// RpcModuleGenerator
// **************************************************************************

// ignore_for_file: unnecessary_import

export 'package:basic_app/test_support/search_module.dart';

import 'package:basic_app/test_support/search_module.dart';
import 'package:dart_orpc/dart_orpc.dart';

class _$SearchModuleContainer {
  _$SearchModuleContainer(this._scope, {required this.searchController});

  final RpcProviderScope _scope;

  final SearchController searchController;

  /// Disposes what the container built, in reverse build order.
  Future<void> dispose() => _scope.dispose();
}

Future<_$SearchModuleContainer> _$createSearchModuleContainer() =>
    RpcProviderScope.build((scope) async {
      final searchController = await scope.own(SearchController());
      return _$SearchModuleContainer(scope, searchController: searchController);
    });

RpcProcedureRegistry _$createSearchModuleProcedureRegistryFromContainer(
  _$SearchModuleContainer container,
) {
  final metadataRegistry = _$searchModuleProcedureMetadata;
  return RpcProcedureRegistry([
    RpcUnaryProcedure<SearchFilterDto, SearchEchoDto>(
      method: 'search.byFilter',
      decodeInput: (rawInput) => decodeRpcInputWithLuthor<SearchFilterDto>(
        rawInput: rawInput,
        method: 'search.byFilter',
        validate: $SearchFilterDtoValidate,
      ),
      encodeOutput: (output) => encodeRpcOutputJsonWithLuthor<SearchEchoDto>(
        output: output,
        method: 'search.byFilter',
        toJson: (output) => output.toJson(),
        validateJson: $SearchEchoDtoSchema.validate,
      ),
      metadata: metadataRegistry['search.byFilter']!,

      handler: (context, input) => container.searchController.byFilter(input),
    ),
  ]);
}

/// Builds the providers and returns the procedures; nothing disposes
/// the providers. Use `buildRpcApp`, whose `close` does, to manage them.
Future<RpcProcedureRegistry> _$createSearchModuleProcedureRegistry() async =>
    _$createSearchModuleProcedureRegistryFromContainer(
      await _$createSearchModuleContainer(),
    );

Future<RpcProcedureRegistry> dartOrpcCreateSearchModuleProcedureRegistry() =>
    _$createSearchModuleProcedureRegistry();

Future<
  ({
    RpcProcedureRegistry procedures,
    RestRouteRegistry restRoutes,
    Future<void> Function() dispose,
  })
>
_$createSearchModuleRuntime() async {
  final container = await _$createSearchModuleContainer();
  return (
    procedures: _$createSearchModuleProcedureRegistryFromContainer(container),
    restRoutes: _$createSearchModuleRestRouteRegistryFromContainer(container),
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
dartOrpcCreateSearchModuleRuntime() => _$createSearchModuleRuntime();

RestRouteRegistry _$createSearchModuleRestRouteRegistryFromContainer(
  _$SearchModuleContainer container,
) {
  final metadataRegistry = _$searchModuleProcedureMetadata;
  return RestRouteRegistry([
    RestUnaryRoute(
      method: 'GET',
      path: '/search',
      handler: (context, request, pathParameters) {
        final status = decodeRestValue(
          rawValue: lookupRestQueryParameter(
            request,
            'status',
            route: 'GET /search',
          ),
          codec: const RestValueCodec.oneOf({
            'open': SearchStatus.open,
            'on_hold': SearchStatus.onHold,
          }),
          source: 'query parameter',
          name: 'status',
          route: 'GET /search',
        );
        final since = decodeOptionalRestValue(
          rawValue: lookupRestQueryParameter(
            request,
            'since',
            route: 'GET /search',
          ),
          codec: RestValueCodec.dateTime,
          source: 'query parameter',
          name: 'since',
          route: 'GET /search',
        );
        final ids = decodeRestValues(
          rawValues: request.queryParametersAll['id'],
          codec: RestValueCodec.integer,
          source: 'query parameter',
          name: 'id',
          route: 'GET /search',
        );
        final tags = decodeOptionalRestValues(
          rawValues: request.queryParametersAll['tag'],
          codec: RestValueCodec.string,
          source: 'query parameter',
          name: 'tag',
          route: 'GET /search',
        );
        final output = container.searchController.byParameters(
          status,
          since,
          ids,
          tags,
        );
        return encodeRpcOutputJsonWithLuthor<SearchEchoDto>(
          output: output,
          method: 'search.byParameters',
          toJson: (output) => output.toJson(),
          validateJson: $SearchEchoDtoSchema.validate,
        );
      },
      metadata: metadataRegistry['search.byParameters']!,
    ),
    RestUnaryRoute.withInput<SearchFilterDto>(
      method: 'GET',
      path: '/search/filter',
      decodeInput: (request, pathParameters) {
        final rawInput = <String, Object?>{};
        rawInput['createdBefore'] = decodeRestValue(
          rawValue: lookupRestQueryParameter(
            request,
            'createdBefore',
            route: 'GET /search/filter',
          ),
          codec: RestValueCodec.dateTimeText,
          source: 'query parameter',
          name: 'createdBefore',
          route: 'GET /search/filter',
        );
        rawInput['tags'] = decodeRestValues(
          rawValues: request.queryParametersAll['tags'],
          codec: RestValueCodec.string,
          source: 'query parameter',
          name: 'tags',
          route: 'GET /search/filter',
        );
        rawInput['status'] = decodeOptionalRestValue(
          rawValue: lookupRestQueryParameter(
            request,
            'status',
            route: 'GET /search/filter',
          ),
          codec: const RestValueCodec.oneOf({
            'open': 'open',
            'on_hold': 'on_hold',
          }),
          source: 'query parameter',
          name: 'status',
          route: 'GET /search/filter',
        );
        rawInput['limit'] = decodeOptionalRestValue(
          rawValue: lookupRestQueryParameter(
            request,
            'limit',
            route: 'GET /search/filter',
          ),
          codec: RestValueCodec.integer,
          source: 'query parameter',
          name: 'limit',
          route: 'GET /search/filter',
        );
        final input = ((rawInput) => decodeRpcInputWithLuthor<SearchFilterDto>(
          rawInput: rawInput,
          method: 'search.byFilter',
          validate: $SearchFilterDtoValidate,
        ))(rawInput);
        return input;
      },
      handler: (context, request, pathParameters, input) {
        final output = container.searchController.byFilter(input);
        return encodeRpcOutputJsonWithLuthor<SearchEchoDto>(
          output: output,
          method: 'search.byFilter',
          toJson: (output) => output.toJson(),
          validateJson: $SearchEchoDtoSchema.validate,
        );
      },
      metadata: metadataRegistry['search.byFilter']!,
    ),
    RestUnaryRoute(
      method: 'GET',
      path: '/search/score/:score',
      handler: (context, request, pathParameters) {
        final score = decodeRestValue(
          rawValue: pathParameters['score'],
          codec: RestValueCodec.number,
          source: 'path parameter',
          name: 'score',
          route: 'GET /search/score/:score',
        );
        final output = container.searchController.byScore(score);
        return output;
      },
      metadata: metadataRegistry['search.byScore']!,
    ),
  ]);
}

/// Builds the providers and returns the REST routes; nothing disposes
/// the providers. Use `buildRpcApp`, whose `close` does, to manage them.
Future<RestRouteRegistry> _$createSearchModuleRestRouteRegistry() async =>
    _$createSearchModuleRestRouteRegistryFromContainer(
      await _$createSearchModuleContainer(),
    );

Future<RestRouteRegistry> dartOrpcCreateSearchModuleRestRouteRegistry() =>
    _$createSearchModuleRestRouteRegistry();

final ProcedureMetadataRegistry _$searchModuleProcedureMetadata =
    ProcedureMetadataRegistry([
      const ProcedureMetadata(
        rpcMethod: 'search.byParameters',
        controllerNamespace: 'search',
        methodName: 'byParameters',
        path: RestProcedureMetadata(method: 'GET', path: '/search'),
        outputTypeCode: 'SearchEchoDto',
        parameters: [
          ProcedureParameterMetadata(
            parameterName: 'status',
            wireName: 'status',
            source: ProcedureParameterSourceKind.query,
            typeCode: 'SearchStatus',
            valueType: DtoEnumType(['open', 'on_hold']),
          ),
          ProcedureParameterMetadata(
            parameterName: 'since',
            wireName: 'since',
            source: ProcedureParameterSourceKind.query,
            typeCode: 'DateTime?',
            valueType: DtoStringType(),
            format: DtoStringFormat.dateTime,
          ),
          ProcedureParameterMetadata(
            parameterName: 'ids',
            wireName: 'id',
            source: ProcedureParameterSourceKind.query,
            typeCode: 'List<int>',
            valueType: DtoListType(DtoIntegerType()),
          ),
          ProcedureParameterMetadata(
            parameterName: 'tags',
            wireName: 'tag',
            source: ProcedureParameterSourceKind.query,
            typeCode: 'List<String>?',
            valueType: DtoListType(DtoStringType()),
          ),
        ],
      ),
      const ProcedureMetadata(
        rpcMethod: 'search.byFilter',
        controllerNamespace: 'search',
        methodName: 'byFilter',
        path: RestProcedureMetadata(method: 'GET', path: '/search/filter'),
        inputTypeCode: 'SearchFilterDto',
        outputTypeCode: 'SearchEchoDto',
        parameters: [
          ProcedureParameterMetadata(
            parameterName: 'createdBefore',
            wireName: 'createdBefore',
            source: ProcedureParameterSourceKind.query,
            typeCode: 'DateTime',
            valueType: DtoStringType(),
            format: DtoStringFormat.dateTime,
          ),
          ProcedureParameterMetadata(
            parameterName: 'tags',
            wireName: 'tags',
            source: ProcedureParameterSourceKind.query,
            typeCode: 'List<String>',
            valueType: DtoListType(DtoStringType()),
          ),
          ProcedureParameterMetadata(
            parameterName: 'status',
            wireName: 'status',
            source: ProcedureParameterSourceKind.query,
            typeCode: 'SearchStatus?',
            valueType: DtoEnumType(['open', 'on_hold']),
          ),
          ProcedureParameterMetadata(
            parameterName: 'limit',
            wireName: 'limit',
            source: ProcedureParameterSourceKind.query,
            typeCode: 'int',
            required: false,
            constraints: DtoFieldConstraints(min: 1, max: 50),
            defaultValue: 10,
          ),
        ],
      ),
      const ProcedureMetadata(
        rpcMethod: 'search.byScore',
        controllerNamespace: 'search',
        methodName: 'byScore',
        path: RestProcedureMetadata(
          method: 'GET',
          path: '/search/score/:score',
        ),
        outputTypeCode: 'double',
        parameters: [
          ProcedureParameterMetadata(
            parameterName: 'score',
            wireName: 'score',
            source: ProcedureParameterSourceKind.path,
            typeCode: 'double',
          ),
        ],
      ),
    ]);

ProcedureMetadataRegistry _$createSearchModuleProcedureMetadataRegistry() =>
    _$searchModuleProcedureMetadata;

ProcedureMetadataRegistry
dartOrpcCreateSearchModuleProcedureMetadataRegistry() =>
    _$createSearchModuleProcedureMetadataRegistry();

JsonObject _$createSearchModuleOpenApiDocument({
  OpenApiDocumentOptions? options,
}) {
  final effectiveOptions = options ?? const OpenApiDocumentOptions();
  return createOpenApiDocument(
    title: effectiveOptions.title ?? 'Search API',
    version: effectiveOptions.version,
    description: effectiveOptions.description,
    servers: effectiveOptions.servers,
    procedures: _$createSearchModuleProcedureMetadataRegistry(),
    schemas: _$createSearchModuleDtoSchemaRegistry(),
    strictSchemas: effectiveOptions.strictSchemas,
  );
}

JsonObject dartOrpcCreateSearchModuleOpenApiDocument({
  OpenApiDocumentOptions? options,
}) => _$createSearchModuleOpenApiDocument(options: options);

Future<RpcHttpApp> _$buildSearchModuleRpcApp({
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
  final effectiveOpenApiTitle = effectiveOpenApi.title ?? 'Search API';
  final effectiveOpenApiPath = effectiveDocs.openApiPath;
  final container = await _$createSearchModuleContainer();
  final procedures = _$createSearchModuleProcedureRegistryFromContainer(
    container,
  );
  final restRoutes = _$createSearchModuleRestRouteRegistryFromContainer(
    container,
  );
  return RpcHttpApp(
    procedures: procedures,
    restRoutes: restRoutes,
    onClose: container.dispose,
    openApiDocument: _$createSearchModuleOpenApiDocument(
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
      procedures: _$createSearchModuleProcedureMetadataRegistry(),
      dtoSchemas: _$createSearchModuleDtoSchemaRegistry(),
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

Future<RpcHttpApp> dartOrpcBuildSearchModuleRpcApp({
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
}) => _$buildSearchModuleRpcApp(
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

DtoSchemaRegistry _$createSearchModuleLocalDtoSchemaRegistry() {
  return DtoSchemaRegistry(const [
    DtoSchemaMetadata(
      name: 'SearchEchoDto',
      fields: [
        DtoFieldMetadata(wireName: 'ids', type: DtoListType(DtoIntegerType())),
        DtoFieldMetadata(wireName: 'tags', type: DtoListType(DtoStringType())),
        DtoFieldMetadata(
          wireName: 'status',
          type: DtoEnumType(['open', 'on_hold']),
          nullable: true,
          required: false,
        ),
        DtoFieldMetadata(
          wireName: 'since',
          type: DtoStringType(),
          nullable: true,
          required: false,
          constraints: DtoFieldConstraints(format: DtoStringFormat.dateTime),
        ),
        DtoFieldMetadata(
          wireName: 'limit',
          type: DtoIntegerType(),
          nullable: true,
          required: false,
        ),
      ],
    ),
    DtoSchemaMetadata(
      name: 'SearchFilterDto',
      fields: [
        DtoFieldMetadata(
          wireName: 'createdBefore',
          type: DtoStringType(),
          constraints: DtoFieldConstraints(format: DtoStringFormat.dateTime),
        ),
        DtoFieldMetadata(wireName: 'tags', type: DtoListType(DtoStringType())),
        DtoFieldMetadata(
          wireName: 'status',
          type: DtoEnumType(['open', 'on_hold']),
          nullable: true,
          required: false,
        ),
        DtoFieldMetadata(
          wireName: 'limit',
          type: DtoIntegerType(),
          required: false,
          constraints: DtoFieldConstraints(min: 1, max: 50),
          defaultValue: 10,
        ),
      ],
    ),
  ]);
}

DtoSchemaRegistry dartOrpcCreateSearchModuleLocalDtoSchemaRegistry() =>
    _$createSearchModuleLocalDtoSchemaRegistry();

DtoSchemaRegistry _$createSearchModuleDtoSchemaRegistry() {
  return DtoSchemaRegistry([
    ..._$createSearchModuleLocalDtoSchemaRegistry().schemas,
  ]);
}

DtoSchemaRegistry dartOrpcCreateSearchModuleDtoSchemaRegistry() =>
    _$createSearchModuleDtoSchemaRegistry();

class SearchClientRoot {
  SearchClientRoot({required RpcClientTransports transports})
    : _transports = transports;

  final RpcClientTransports _transports;

  late final search = SearchClient(_transports);
}

class SearchClient {
  SearchClient(this._transports);

  final RpcClientTransports _transports;

  Future<SearchEchoDto> byFilter(SearchFilterDto input) {
    return RpcCaller(
      _transports.requireUnary('search.byFilter'),
    ).call<SearchEchoDto>(
      method: 'search.byFilter',
      input: input.toJson(),
      options: null,
      decode: (json) => SearchEchoDto.fromJson(
        Map<String, dynamic>.from(
          expectJsonObject(json, context: 'RPC response for "search.byFilter"'),
        ),
      ),
    );
  }
}

extension DartOrpcSearchModuleGenerated on SearchModule {
  Future<RpcProcedureRegistry> procedureRegistry() =>
      dartOrpcCreateSearchModuleProcedureRegistry();
  Future<RestRouteRegistry> restRouteRegistry() =>
      dartOrpcCreateSearchModuleRestRouteRegistry();
  ProcedureMetadataRegistry procedureMetadata() =>
      dartOrpcCreateSearchModuleProcedureMetadataRegistry();
  DtoSchemaRegistry dtoSchemaRegistry() =>
      dartOrpcCreateSearchModuleDtoSchemaRegistry();
  JsonObject openApiDocument({OpenApiDocumentOptions? options}) =>
      dartOrpcCreateSearchModuleOpenApiDocument(options: options);
  Future<RpcHttpApp> buildRpcApp({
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
  }) => dartOrpcBuildSearchModuleRpcApp(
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
  SearchClientRoot createClient({required RpcClientTransports transports}) =>
      SearchClientRoot(transports: transports);
}
