// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// **************************************************************************
// RpcModuleGenerator
// **************************************************************************

// ignore_for_file: unnecessary_import

export 'package:basic_app/database/database_module.dart';

import 'package:basic_app/database/app_database.dart';
import 'package:basic_app/database/database_module.dart';
import 'package:dart_orpc/dart_orpc.dart';

/// Replacements for the providers of an app built from
/// [DatabaseModule], for tests.
///
/// Each field that is set replaces that provider for everything
/// that depends on it. The app does not build, initialize or
/// dispose a replacement: whoever passes it owns it.
final class DatabaseModuleOverrides {
  const DatabaseModuleOverrides({this.appDatabase});

  final AppDatabase? appDatabase;
}

class _$DatabaseModuleContainer {
  _$DatabaseModuleContainer(this._scope, {required this.appDatabase});

  final RpcProviderScope _scope;

  final AppDatabase appDatabase;

  /// Disposes what the container built, in reverse build order.
  Future<void> dispose() => _scope.dispose();
}

Future<_$DatabaseModuleContainer> _$createDatabaseModuleContainer({
  DatabaseModuleOverrides overrides = const DatabaseModuleOverrides(),
}) => RpcProviderScope.build((scope) async {
  final appDatabase =
      overrides.appDatabase ?? await scope.own(AppDatabase.atDefaultPath());
  return _$DatabaseModuleContainer(scope, appDatabase: appDatabase);
});

RpcProcedureRegistry _$createDatabaseModuleProcedureRegistryFromContainer(
  _$DatabaseModuleContainer container,
) {
  return RpcProcedureRegistry([]);
}

/// Builds the providers and returns the procedures; nothing disposes
/// the providers. Use `buildRpcApp`, whose `close` does, to manage them.
Future<RpcProcedureRegistry> _$createDatabaseModuleProcedureRegistry({
  DatabaseModuleOverrides overrides = const DatabaseModuleOverrides(),
}) async => _$createDatabaseModuleProcedureRegistryFromContainer(
  await _$createDatabaseModuleContainer(overrides: overrides),
);

Future<RpcProcedureRegistry> dartOrpcCreateDatabaseModuleProcedureRegistry({
  DatabaseModuleOverrides overrides = const DatabaseModuleOverrides(),
}) => _$createDatabaseModuleProcedureRegistry(overrides: overrides);

Future<
  ({
    RpcProcedureRegistry procedures,
    RestRouteRegistry restRoutes,
    Future<void> Function() dispose,
  })
>
_$createDatabaseModuleRuntime({
  DatabaseModuleOverrides overrides = const DatabaseModuleOverrides(),
}) async {
  final container = await _$createDatabaseModuleContainer(overrides: overrides);
  return (
    procedures: _$createDatabaseModuleProcedureRegistryFromContainer(container),
    restRoutes: _$createDatabaseModuleRestRouteRegistryFromContainer(container),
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
dartOrpcCreateDatabaseModuleRuntime({
  DatabaseModuleOverrides overrides = const DatabaseModuleOverrides(),
}) => _$createDatabaseModuleRuntime(overrides: overrides);

RestRouteRegistry _$createDatabaseModuleRestRouteRegistryFromContainer(
  _$DatabaseModuleContainer container,
) {
  return RestRouteRegistry([]);
}

/// Builds the providers and returns the REST routes; nothing disposes
/// the providers. Use `buildRpcApp`, whose `close` does, to manage them.
Future<RestRouteRegistry> _$createDatabaseModuleRestRouteRegistry({
  DatabaseModuleOverrides overrides = const DatabaseModuleOverrides(),
}) async => _$createDatabaseModuleRestRouteRegistryFromContainer(
  await _$createDatabaseModuleContainer(overrides: overrides),
);

Future<RestRouteRegistry> dartOrpcCreateDatabaseModuleRestRouteRegistry({
  DatabaseModuleOverrides overrides = const DatabaseModuleOverrides(),
}) => _$createDatabaseModuleRestRouteRegistry(overrides: overrides);

final ProcedureMetadataRegistry _$databaseModuleProcedureMetadata =
    ProcedureMetadataRegistry([]);

ProcedureMetadataRegistry _$createDatabaseModuleProcedureMetadataRegistry() =>
    _$databaseModuleProcedureMetadata;

ProcedureMetadataRegistry
dartOrpcCreateDatabaseModuleProcedureMetadataRegistry() =>
    _$createDatabaseModuleProcedureMetadataRegistry();

JsonObject _$createDatabaseModuleOpenApiDocument({
  OpenApiDocumentOptions? options,
}) {
  final effectiveOptions = options ?? const OpenApiDocumentOptions();
  return createOpenApiDocument(
    title: effectiveOptions.title ?? 'Database API',
    version: effectiveOptions.version,
    description: effectiveOptions.description,
    servers: effectiveOptions.servers,
    procedures: _$createDatabaseModuleProcedureMetadataRegistry(),
    schemas: _$createDatabaseModuleDtoSchemaRegistry(),
    strictSchemas: effectiveOptions.strictSchemas,
  );
}

JsonObject dartOrpcCreateDatabaseModuleOpenApiDocument({
  OpenApiDocumentOptions? options,
}) => _$createDatabaseModuleOpenApiDocument(options: options);

Future<RpcHttpApp> _$buildDatabaseModuleRpcApp({
  DatabaseModuleOverrides overrides = const DatabaseModuleOverrides(),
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
  final effectiveOpenApiTitle = effectiveOpenApi.title ?? 'Database API';
  final effectiveOpenApiPath = effectiveDocs.openApiPath;
  final container = await _$createDatabaseModuleContainer(overrides: overrides);
  final procedures = _$createDatabaseModuleProcedureRegistryFromContainer(
    container,
  );
  final restRoutes = _$createDatabaseModuleRestRouteRegistryFromContainer(
    container,
  );
  return RpcHttpApp(
    procedures: procedures,
    restRoutes: restRoutes,
    onClose: container.dispose,
    openApiDocument: _$createDatabaseModuleOpenApiDocument(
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
      procedures: _$createDatabaseModuleProcedureMetadataRegistry(),
      dtoSchemas: _$createDatabaseModuleDtoSchemaRegistry(),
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

Future<RpcHttpApp> dartOrpcBuildDatabaseModuleRpcApp({
  DatabaseModuleOverrides overrides = const DatabaseModuleOverrides(),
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
}) => _$buildDatabaseModuleRpcApp(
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

DtoSchemaRegistry _$createDatabaseModuleLocalDtoSchemaRegistry() {
  return DtoSchemaRegistry(const []);
}

DtoSchemaRegistry dartOrpcCreateDatabaseModuleLocalDtoSchemaRegistry() =>
    _$createDatabaseModuleLocalDtoSchemaRegistry();

DtoSchemaRegistry _$createDatabaseModuleDtoSchemaRegistry() {
  return DtoSchemaRegistry([
    ..._$createDatabaseModuleLocalDtoSchemaRegistry().schemas,
  ]);
}

DtoSchemaRegistry dartOrpcCreateDatabaseModuleDtoSchemaRegistry() =>
    _$createDatabaseModuleDtoSchemaRegistry();

class DatabaseClient {
  DatabaseClient({required RpcClientTransports transports});
}

extension DartOrpcDatabaseModuleGenerated on DatabaseModule {
  Future<RpcProcedureRegistry> procedureRegistry({
    DatabaseModuleOverrides overrides = const DatabaseModuleOverrides(),
  }) => dartOrpcCreateDatabaseModuleProcedureRegistry(overrides: overrides);
  Future<RestRouteRegistry> restRouteRegistry({
    DatabaseModuleOverrides overrides = const DatabaseModuleOverrides(),
  }) => dartOrpcCreateDatabaseModuleRestRouteRegistry(overrides: overrides);
  ProcedureMetadataRegistry procedureMetadata() =>
      dartOrpcCreateDatabaseModuleProcedureMetadataRegistry();
  DtoSchemaRegistry dtoSchemaRegistry() =>
      dartOrpcCreateDatabaseModuleDtoSchemaRegistry();
  JsonObject openApiDocument({OpenApiDocumentOptions? options}) =>
      dartOrpcCreateDatabaseModuleOpenApiDocument(options: options);
  Future<RpcHttpApp> buildRpcApp({
    DatabaseModuleOverrides overrides = const DatabaseModuleOverrides(),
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
  }) => dartOrpcBuildDatabaseModuleRpcApp(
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
  DatabaseClient createClient({required RpcClientTransports transports}) =>
      DatabaseClient(transports: transports);
}
