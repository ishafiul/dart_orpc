// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// **************************************************************************
// RpcModuleGenerator
// **************************************************************************

// ignore_for_file: unnecessary_import

export 'package:basic_app/test_support/partner_module.dart';

import 'package:basic_app/test_support/partner_module.dart';
import 'package:dart_orpc/dart_orpc.dart';

/// Replacements for the providers of an app built from
/// [PartnerModule], for tests.
///
/// Each field that is set replaces that provider for everything
/// that depends on it. The app does not build, initialize or
/// dispose a replacement: whoever passes it owns it.
final class PartnerModuleOverrides {
  const PartnerModuleOverrides({this.partnerKeyGuard});

  final PartnerKeyGuard? partnerKeyGuard;
}

class _$PartnerModuleContainer {
  _$PartnerModuleContainer(
    this._scope, {
    required this.partnerKeyGuard,
    required this.partnerController,
  });

  final RpcProviderScope _scope;

  final PartnerKeyGuard partnerKeyGuard;

  final PartnerController partnerController;

  /// Disposes what the container built, in reverse build order.
  Future<void> dispose() => _scope.dispose();
}

Future<_$PartnerModuleContainer> _$createPartnerModuleContainer({
  PartnerModuleOverrides overrides = const PartnerModuleOverrides(),
}) => RpcProviderScope.build((scope) async {
  final partnerKeyGuard =
      overrides.partnerKeyGuard ?? await scope.own(PartnerKeyGuard());
  final partnerController = await scope.own(PartnerController());
  return _$PartnerModuleContainer(
    scope,
    partnerKeyGuard: partnerKeyGuard,
    partnerController: partnerController,
  );
});

RpcProcedureRegistry _$createPartnerModuleProcedureRegistryFromContainer(
  _$PartnerModuleContainer container,
) {
  final metadataRegistry = _$partnerModuleProcedureMetadata;
  return RpcProcedureRegistry([
    RpcUnaryProcedure<Null, String>(
      method: 'partner.whoAmI',
      decodeInput: (rawInput) =>
          expectNoRpcInput(rawInput, context: 'RPC method "partner.whoAmI"'),
      encodeOutput: (output) => output,
      metadata: metadataRegistry['partner.whoAmI']!,
      guards: [container.partnerKeyGuard],

      handler: (context, input) => container.partnerController.whoAmI(context),
    ),
  ]);
}

/// Builds the providers and returns the procedures; nothing disposes
/// the providers. Use `buildRpcApp`, whose `close` does, to manage them.
Future<RpcProcedureRegistry> _$createPartnerModuleProcedureRegistry({
  PartnerModuleOverrides overrides = const PartnerModuleOverrides(),
}) async => _$createPartnerModuleProcedureRegistryFromContainer(
  await _$createPartnerModuleContainer(overrides: overrides),
);

Future<RpcProcedureRegistry> dartOrpcCreatePartnerModuleProcedureRegistry({
  PartnerModuleOverrides overrides = const PartnerModuleOverrides(),
}) => _$createPartnerModuleProcedureRegistry(overrides: overrides);

Future<
  ({
    RpcProcedureRegistry procedures,
    RestRouteRegistry restRoutes,
    Future<void> Function() dispose,
  })
>
_$createPartnerModuleRuntime({
  PartnerModuleOverrides overrides = const PartnerModuleOverrides(),
}) async {
  final container = await _$createPartnerModuleContainer(overrides: overrides);
  return (
    procedures: _$createPartnerModuleProcedureRegistryFromContainer(container),
    restRoutes: _$createPartnerModuleRestRouteRegistryFromContainer(container),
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
dartOrpcCreatePartnerModuleRuntime({
  PartnerModuleOverrides overrides = const PartnerModuleOverrides(),
}) => _$createPartnerModuleRuntime(overrides: overrides);

RestRouteRegistry _$createPartnerModuleRestRouteRegistryFromContainer(
  _$PartnerModuleContainer container,
) {
  final metadataRegistry = _$partnerModuleProcedureMetadata;
  return RestRouteRegistry([
    RestUnaryRoute(
      method: 'GET',
      path: '/partner/me',
      handler: (context, request, pathParameters) {
        final output = container.partnerController.whoAmI(context);
        return output;
      },
      metadata: metadataRegistry['partner.whoAmI']!,
      guards: [container.partnerKeyGuard],
    ),
  ]);
}

/// Builds the providers and returns the REST routes; nothing disposes
/// the providers. Use `buildRpcApp`, whose `close` does, to manage them.
Future<RestRouteRegistry> _$createPartnerModuleRestRouteRegistry({
  PartnerModuleOverrides overrides = const PartnerModuleOverrides(),
}) async => _$createPartnerModuleRestRouteRegistryFromContainer(
  await _$createPartnerModuleContainer(overrides: overrides),
);

Future<RestRouteRegistry> dartOrpcCreatePartnerModuleRestRouteRegistry({
  PartnerModuleOverrides overrides = const PartnerModuleOverrides(),
}) => _$createPartnerModuleRestRouteRegistry(overrides: overrides);

final ProcedureMetadataRegistry _$partnerModuleProcedureMetadata =
    ProcedureMetadataRegistry([
      const ProcedureMetadata(
        rpcMethod: 'partner.whoAmI',
        controllerNamespace: 'partner',
        methodName: 'whoAmI',
        path: RestProcedureMetadata(method: 'GET', path: '/partner/me'),
        outputTypeCode: 'String',
        guardTypes: ['PartnerKeyGuard'],
        securityRequirements: [
          ProcedureSecurityRequirement.apiKey(
            'partnerKey',
            header: 'x-partner-key',
          ),
        ],
      ),
    ]);

ProcedureMetadataRegistry _$createPartnerModuleProcedureMetadataRegistry() =>
    _$partnerModuleProcedureMetadata;

ProcedureMetadataRegistry
dartOrpcCreatePartnerModuleProcedureMetadataRegistry() =>
    _$createPartnerModuleProcedureMetadataRegistry();

JsonObject _$createPartnerModuleOpenApiDocument({
  OpenApiDocumentOptions? options,
}) {
  final effectiveOptions = options ?? const OpenApiDocumentOptions();
  return createOpenApiDocument(
    title: effectiveOptions.title ?? 'Partner API',
    version: effectiveOptions.version,
    description: effectiveOptions.description,
    servers: effectiveOptions.servers,
    procedures: _$createPartnerModuleProcedureMetadataRegistry(),
    schemas: _$createPartnerModuleDtoSchemaRegistry(),
    strictSchemas: effectiveOptions.strictSchemas,
  );
}

JsonObject dartOrpcCreatePartnerModuleOpenApiDocument({
  OpenApiDocumentOptions? options,
}) => _$createPartnerModuleOpenApiDocument(options: options);

Future<RpcHttpApp> _$buildPartnerModuleRpcApp({
  PartnerModuleOverrides overrides = const PartnerModuleOverrides(),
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
  final effectiveOpenApiTitle = effectiveOpenApi.title ?? 'Partner API';
  final effectiveOpenApiPath = effectiveDocs.openApiPath;
  final container = await _$createPartnerModuleContainer(overrides: overrides);
  final procedures = _$createPartnerModuleProcedureRegistryFromContainer(
    container,
  );
  final restRoutes = _$createPartnerModuleRestRouteRegistryFromContainer(
    container,
  );
  return RpcHttpApp(
    procedures: procedures,
    restRoutes: restRoutes,
    onClose: container.dispose,
    openApiDocument: _$createPartnerModuleOpenApiDocument(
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
      procedures: _$createPartnerModuleProcedureMetadataRegistry(),
      dtoSchemas: _$createPartnerModuleDtoSchemaRegistry(),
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

Future<RpcHttpApp> dartOrpcBuildPartnerModuleRpcApp({
  PartnerModuleOverrides overrides = const PartnerModuleOverrides(),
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
}) => _$buildPartnerModuleRpcApp(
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

DtoSchemaRegistry _$createPartnerModuleLocalDtoSchemaRegistry() {
  return DtoSchemaRegistry(const []);
}

DtoSchemaRegistry dartOrpcCreatePartnerModuleLocalDtoSchemaRegistry() =>
    _$createPartnerModuleLocalDtoSchemaRegistry();

DtoSchemaRegistry _$createPartnerModuleDtoSchemaRegistry() {
  return DtoSchemaRegistry([
    ..._$createPartnerModuleLocalDtoSchemaRegistry().schemas,
  ]);
}

DtoSchemaRegistry dartOrpcCreatePartnerModuleDtoSchemaRegistry() =>
    _$createPartnerModuleDtoSchemaRegistry();

class PartnerClientRoot {
  PartnerClientRoot({required RpcClientTransports transports})
    : _transports = transports;

  final RpcClientTransports _transports;

  late final partner = PartnerClient(_transports);
}

class PartnerClient {
  PartnerClient(this._transports);

  final RpcClientTransports _transports;

  Future<String> whoAmI({RpcCallOptions? options}) {
    return RpcCaller(_transports.requireUnary('partner.whoAmI')).call<String>(
      method: 'partner.whoAmI',
      options: options,
      decode: (json) => json as String,
    );
  }
}

extension DartOrpcPartnerModuleGenerated on PartnerModule {
  Future<RpcProcedureRegistry> procedureRegistry({
    PartnerModuleOverrides overrides = const PartnerModuleOverrides(),
  }) => dartOrpcCreatePartnerModuleProcedureRegistry(overrides: overrides);
  Future<RestRouteRegistry> restRouteRegistry({
    PartnerModuleOverrides overrides = const PartnerModuleOverrides(),
  }) => dartOrpcCreatePartnerModuleRestRouteRegistry(overrides: overrides);
  ProcedureMetadataRegistry procedureMetadata() =>
      dartOrpcCreatePartnerModuleProcedureMetadataRegistry();
  DtoSchemaRegistry dtoSchemaRegistry() =>
      dartOrpcCreatePartnerModuleDtoSchemaRegistry();
  JsonObject openApiDocument({OpenApiDocumentOptions? options}) =>
      dartOrpcCreatePartnerModuleOpenApiDocument(options: options);
  Future<RpcHttpApp> buildRpcApp({
    PartnerModuleOverrides overrides = const PartnerModuleOverrides(),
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
  }) => dartOrpcBuildPartnerModuleRpcApp(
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
  PartnerClientRoot createClient({required RpcClientTransports transports}) =>
      PartnerClientRoot(transports: transports);
}
