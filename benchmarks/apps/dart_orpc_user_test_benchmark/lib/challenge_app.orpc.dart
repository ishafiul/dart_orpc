// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// **************************************************************************
// RpcModuleGenerator
// **************************************************************************

// ignore_for_file: unnecessary_import

export 'package:dart_orpc_user_test_benchmark/challenge_app.dart';
export 'package:dart_orpc_user_test_benchmark/challenge_dtos.dart';

import 'package:dart_orpc/dart_orpc.dart';
import 'package:dart_orpc_user_test_benchmark/challenge_app.dart';
import 'package:dart_orpc_user_test_benchmark/challenge_auth.dart';
import 'package:dart_orpc_user_test_benchmark/challenge_database.dart';
import 'package:dart_orpc_user_test_benchmark/challenge_dtos.dart';
import 'package:dart_orpc_user_test_benchmark/challenge_service.dart';

/// Replacements for the providers of an app built from
/// [ChallengeModule], for tests.
///
/// Each field that is set replaces that provider for everything
/// that depends on it. The app does not build, initialize or
/// dispose a replacement: whoever passes it owns it.
final class ChallengeModuleOverrides {
  const ChallengeModuleOverrides({
    this.challengeDatabase,
    this.challengeService,
    this.challengeBearerGuard,
  });

  final ChallengeDatabase? challengeDatabase;
  final ChallengeService? challengeService;
  final ChallengeBearerGuard? challengeBearerGuard;
}

class _$ChallengeModuleContainer {
  _$ChallengeModuleContainer(
    this._scope, {
    required this.challengeDatabase,
    required this.challengeService,
    required this.challengeBearerGuard,
    required this.healthController,
    required this.postReadController,
    required this.postWriteController,
  });

  final RpcProviderScope _scope;

  final ChallengeDatabase challengeDatabase;

  final ChallengeService challengeService;

  final ChallengeBearerGuard challengeBearerGuard;

  final HealthController healthController;

  final PostReadController postReadController;

  final PostWriteController postWriteController;

  /// Disposes what the container built, in reverse build order.
  Future<void> dispose() => _scope.dispose();
}

Future<_$ChallengeModuleContainer> _$createChallengeModuleContainer({
  ChallengeModuleOverrides overrides = const ChallengeModuleOverrides(),
}) => RpcProviderScope.build((scope) async {
  final challengeDatabase =
      overrides.challengeDatabase ?? await scope.own(ChallengeDatabase());
  final challengeService =
      overrides.challengeService ??
      await scope.own(ChallengeService(challengeDatabase));
  final challengeBearerGuard =
      overrides.challengeBearerGuard ?? await scope.own(ChallengeBearerGuard());
  final healthController = await scope.own(HealthController(challengeService));
  final postReadController = await scope.own(
    PostReadController(challengeService),
  );
  final postWriteController = await scope.own(
    PostWriteController(challengeService),
  );
  return _$ChallengeModuleContainer(
    scope,
    challengeDatabase: challengeDatabase,
    challengeService: challengeService,
    challengeBearerGuard: challengeBearerGuard,
    healthController: healthController,
    postReadController: postReadController,
    postWriteController: postWriteController,
  );
});

RpcProcedureRegistry _$createChallengeModuleProcedureRegistryFromContainer(
  _$ChallengeModuleContainer container,
) {
  final metadataRegistry = _$challengeModuleProcedureMetadata;
  return RpcProcedureRegistry([
    RpcUnaryProcedure<Null, HealthResponseDto>(
      method: 'health.health',
      decodeInput: (rawInput) =>
          expectNoRpcInput(rawInput, context: 'RPC method "health.health"'),
      encodeOutput: (output) => output.toJson(),
      metadata: metadataRegistry['health.health']!,

      handler: (context, input) => container.healthController.health(),
    ),
    RpcUnaryProcedure<Null, FeedResponseDto>(
      method: 'posts.feed',
      decodeInput: (rawInput) =>
          expectNoRpcInput(rawInput, context: 'RPC method "posts.feed"'),
      encodeOutput: (output) => output,
      metadata: metadataRegistry['posts.feed']!,

      handler: (context, input) => container.postReadController.feed(),
    ),
  ]);
}

/// Builds the providers and returns the procedures; nothing disposes
/// the providers. Use `buildRpcApp`, whose `close` does, to manage them.
Future<RpcProcedureRegistry> _$createChallengeModuleProcedureRegistry({
  ChallengeModuleOverrides overrides = const ChallengeModuleOverrides(),
}) async => _$createChallengeModuleProcedureRegistryFromContainer(
  await _$createChallengeModuleContainer(overrides: overrides),
);

Future<RpcProcedureRegistry> dartOrpcCreateChallengeModuleProcedureRegistry({
  ChallengeModuleOverrides overrides = const ChallengeModuleOverrides(),
}) => _$createChallengeModuleProcedureRegistry(overrides: overrides);

Future<
  ({
    RpcProcedureRegistry procedures,
    RestRouteRegistry restRoutes,
    Future<void> Function() dispose,
  })
>
_$createChallengeModuleRuntime({
  ChallengeModuleOverrides overrides = const ChallengeModuleOverrides(),
}) async {
  final container = await _$createChallengeModuleContainer(
    overrides: overrides,
  );
  return (
    procedures: _$createChallengeModuleProcedureRegistryFromContainer(
      container,
    ),
    restRoutes: _$createChallengeModuleRestRouteRegistryFromContainer(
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
dartOrpcCreateChallengeModuleRuntime({
  ChallengeModuleOverrides overrides = const ChallengeModuleOverrides(),
}) => _$createChallengeModuleRuntime(overrides: overrides);

RestRouteRegistry _$createChallengeModuleRestRouteRegistryFromContainer(
  _$ChallengeModuleContainer container,
) {
  final metadataRegistry = _$challengeModuleProcedureMetadata;
  return RestRouteRegistry([
    RestUnaryRoute(
      method: 'GET',
      path: '/health',
      handler: (context, request, pathParameters) {
        final output = container.healthController.health();
        return output.toJson();
      },
      metadata: metadataRegistry['health.health']!,
    ),
    RestUnaryRoute(
      method: 'GET',
      path: '/feed',
      handler: (context, request, pathParameters) {
        final output = container.postReadController.feed();
        return output;
      },
      metadata: metadataRegistry['posts.feed']!,
    ),
    RestUnaryRoute(
      method: 'GET',
      path: '/posts/:id',
      handler: (context, request, pathParameters) {
        final id = decodeRestValue(
          rawValue: pathParameters['id'],
          codec: RestValueCodec.string,
          source: 'path parameter',
          name: 'id',
          route: 'GET /posts/:id',
        );
        final output = container.postReadController.getById(id);
        return output;
      },
      metadata: metadataRegistry['posts.getById']!,
    ),
    RestUnaryRoute(
      method: 'POST',
      path: '/posts',
      handler: (context, request, pathParameters) {
        final body = decodeRestBody<Map<String, Object?>>(
          rawBody: request.body,
          route: 'POST /posts',
          parameterName: 'body',
          decode: (rawBody) =>
              expectJsonObject(rawBody, context: 'POST /posts body'),
        );
        final output = container.postWriteController.create(context, body);
        return output;
      },
      metadata: metadataRegistry['posts.create']!,
      guards: [container.challengeBearerGuard],
    ),
    RestUnaryRoute(
      method: 'POST',
      path: '/posts/:id/like',
      handler: (context, request, pathParameters) {
        final id = decodeRestValue(
          rawValue: pathParameters['id'],
          codec: RestValueCodec.string,
          source: 'path parameter',
          name: 'id',
          route: 'POST /posts/:id/like',
        );
        final output = container.postWriteController.like(context, id);
        return output.toJson();
      },
      metadata: metadataRegistry['posts.like']!,
      guards: [container.challengeBearerGuard],
    ),
  ]);
}

/// Builds the providers and returns the REST routes; nothing disposes
/// the providers. Use `buildRpcApp`, whose `close` does, to manage them.
Future<RestRouteRegistry> _$createChallengeModuleRestRouteRegistry({
  ChallengeModuleOverrides overrides = const ChallengeModuleOverrides(),
}) async => _$createChallengeModuleRestRouteRegistryFromContainer(
  await _$createChallengeModuleContainer(overrides: overrides),
);

Future<RestRouteRegistry> dartOrpcCreateChallengeModuleRestRouteRegistry({
  ChallengeModuleOverrides overrides = const ChallengeModuleOverrides(),
}) => _$createChallengeModuleRestRouteRegistry(overrides: overrides);

final ProcedureMetadataRegistry _$challengeModuleProcedureMetadata =
    ProcedureMetadataRegistry([
      const ProcedureMetadata(
        rpcMethod: 'health.health',
        controllerNamespace: 'health',
        methodName: 'health',
        path: RestProcedureMetadata(method: 'GET', path: '/health'),
        outputTypeCode: 'HealthResponseDto',
      ),
      const ProcedureMetadata(
        rpcMethod: 'posts.feed',
        controllerNamespace: 'posts',
        methodName: 'feed',
        path: RestProcedureMetadata(method: 'GET', path: '/feed'),
        outputTypeCode: 'FeedResponseDto',
      ),
      const ProcedureMetadata(
        rpcMethod: 'posts.getById',
        controllerNamespace: 'posts',
        methodName: 'getById',
        path: RestProcedureMetadata(method: 'GET', path: '/posts/:id'),
        outputTypeCode: 'PostResponseDto',
        parameters: [
          ProcedureParameterMetadata(
            parameterName: 'id',
            wireName: 'id',
            source: ProcedureParameterSourceKind.path,
            typeCode: 'String',
          ),
        ],
      ),
      const ProcedureMetadata(
        rpcMethod: 'posts.create',
        controllerNamespace: 'posts',
        methodName: 'create',
        path: RestProcedureMetadata(method: 'POST', path: '/posts'),
        outputTypeCode: 'CreatePostResponseDto',
        guardTypes: ['ChallengeBearerGuard'],
        securityRequirements: [ProcedureSecurityRequirement('bearerAuth')],
        parameters: [
          ProcedureParameterMetadata(
            parameterName: 'body',
            wireName: 'body',
            source: ProcedureParameterSourceKind.body,
            typeCode: 'Map<String, Object?>',
          ),
        ],
      ),
      const ProcedureMetadata(
        rpcMethod: 'posts.like',
        controllerNamespace: 'posts',
        methodName: 'like',
        path: RestProcedureMetadata(method: 'POST', path: '/posts/:id/like'),
        outputTypeCode: 'LikeResponseDto',
        guardTypes: ['ChallengeBearerGuard'],
        securityRequirements: [ProcedureSecurityRequirement('bearerAuth')],
        parameters: [
          ProcedureParameterMetadata(
            parameterName: 'id',
            wireName: 'id',
            source: ProcedureParameterSourceKind.path,
            typeCode: 'String',
          ),
        ],
      ),
    ]);

ProcedureMetadataRegistry _$createChallengeModuleProcedureMetadataRegistry() =>
    _$challengeModuleProcedureMetadata;

ProcedureMetadataRegistry
dartOrpcCreateChallengeModuleProcedureMetadataRegistry() =>
    _$createChallengeModuleProcedureMetadataRegistry();

JsonObject _$createChallengeModuleOpenApiDocument({
  OpenApiDocumentOptions? options,
}) {
  final effectiveOptions = options ?? const OpenApiDocumentOptions();
  return createOpenApiDocument(
    title: effectiveOptions.title ?? 'Challenge API',
    version: effectiveOptions.version,
    description: effectiveOptions.description,
    servers: effectiveOptions.servers,
    procedures: _$createChallengeModuleProcedureMetadataRegistry(),
    schemas: _$createChallengeModuleDtoSchemaRegistry(),
  );
}

JsonObject dartOrpcCreateChallengeModuleOpenApiDocument({
  OpenApiDocumentOptions? options,
}) => _$createChallengeModuleOpenApiDocument(options: options);

Future<RpcHttpApp> _$buildChallengeModuleRpcApp({
  ChallengeModuleOverrides overrides = const ChallengeModuleOverrides(),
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
  final effectiveOpenApiTitle = effectiveOpenApi.title ?? 'Challenge API';
  final effectiveOpenApiPath = effectiveDocs.openApiPath;
  final container = await _$createChallengeModuleContainer(
    overrides: overrides,
  );
  final procedures = _$createChallengeModuleProcedureRegistryFromContainer(
    container,
  );
  final restRoutes = _$createChallengeModuleRestRouteRegistryFromContainer(
    container,
  );
  return RpcHttpApp(
    procedures: procedures,
    restRoutes: restRoutes,
    onClose: container.dispose,
    openApiDocument: _$createChallengeModuleOpenApiDocument(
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

Future<RpcHttpApp> dartOrpcBuildChallengeModuleRpcApp({
  ChallengeModuleOverrides overrides = const ChallengeModuleOverrides(),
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
}) => _$buildChallengeModuleRpcApp(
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

DtoSchemaRegistry _$createChallengeModuleLocalDtoSchemaRegistry() {
  return DtoSchemaRegistry(const []);
}

DtoSchemaRegistry dartOrpcCreateChallengeModuleLocalDtoSchemaRegistry() =>
    _$createChallengeModuleLocalDtoSchemaRegistry();

DtoSchemaRegistry _$createChallengeModuleDtoSchemaRegistry() {
  return DtoSchemaRegistry([
    ..._$createChallengeModuleLocalDtoSchemaRegistry().schemas,
  ]);
}

DtoSchemaRegistry dartOrpcCreateChallengeModuleDtoSchemaRegistry() =>
    _$createChallengeModuleDtoSchemaRegistry();

class ChallengeClient {
  ChallengeClient({required RpcClientTransports transports})
    : _transports = transports;

  final RpcClientTransports _transports;

  late final health = HealthClient(_transports);
  late final posts = PostReadClient(_transports);
}

class HealthClient {
  HealthClient(this._transports);

  final RpcClientTransports _transports;

  Future<HealthResponseDto> health() {
    return RpcCaller(
      _transports.requireUnary('health.health'),
    ).call<HealthResponseDto>(
      method: 'health.health',
      options: null,
      decode: (json) => HealthResponseDto.fromJson(
        Map<String, dynamic>.from(
          expectJsonObject(json, context: 'RPC response for "health.health"'),
        ),
      ),
    );
  }
}

class PostReadClient {
  PostReadClient(this._transports);

  final RpcClientTransports _transports;

  Future<FeedResponseDto> feed() {
    return RpcCaller(_transports.requireUnary('posts.feed'))
        .call<FeedResponseDto>(
          method: 'posts.feed',
          options: null,
          decode: (json) => FeedResponseDto.fromJson(
            Map<String, dynamic>.from(
              expectJsonObject(json, context: 'RPC response for "posts.feed"'),
            ),
          ),
        );
  }
}

extension DartOrpcChallengeModuleGenerated on ChallengeModule {
  Future<RpcProcedureRegistry> procedureRegistry({
    ChallengeModuleOverrides overrides = const ChallengeModuleOverrides(),
  }) => dartOrpcCreateChallengeModuleProcedureRegistry(overrides: overrides);
  Future<RestRouteRegistry> restRouteRegistry({
    ChallengeModuleOverrides overrides = const ChallengeModuleOverrides(),
  }) => dartOrpcCreateChallengeModuleRestRouteRegistry(overrides: overrides);
  ProcedureMetadataRegistry procedureMetadata() =>
      dartOrpcCreateChallengeModuleProcedureMetadataRegistry();
  DtoSchemaRegistry dtoSchemaRegistry() =>
      dartOrpcCreateChallengeModuleDtoSchemaRegistry();
  JsonObject openApiDocument({OpenApiDocumentOptions? options}) =>
      dartOrpcCreateChallengeModuleOpenApiDocument(options: options);
  Future<RpcHttpApp> buildRpcApp({
    ChallengeModuleOverrides overrides = const ChallengeModuleOverrides(),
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
  }) => dartOrpcBuildChallengeModuleRpcApp(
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
  ChallengeClient createClient({required RpcClientTransports transports}) =>
      ChallengeClient(transports: transports);
}
