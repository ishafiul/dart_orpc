// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// **************************************************************************
// RpcModuleGenerator
// **************************************************************************

// ignore_for_file: unnecessary_import

export 'package:plaintext_dart_orpc_server/hello.dart';

import 'package:dart_orpc/dart_orpc.dart';
import 'package:plaintext_dart_orpc_server/hello.dart';

class _$HelloModuleContainer {
  _$HelloModuleContainer({required this.helloController});

  final HelloController helloController;

  Future<void> dispose() => disposeRpcProviders([helloController]);
}

_$HelloModuleContainer _$createHelloModuleContainer() {
  final helloController = HelloController();

  return _$HelloModuleContainer(helloController: helloController);
}

RpcProcedureRegistry _$createHelloModuleProcedureRegistryFromContainer(
  _$HelloModuleContainer container,
) {
  final metadataRegistry = _$helloModuleProcedureMetadata;
  return RpcProcedureRegistry([
    RpcUnaryProcedure<Null, MessageDto>(
      method: 'hello.plaintext',
      decodeInput: (rawInput) =>
          expectNoRpcInput(rawInput, context: 'RPC method "hello.plaintext"'),
      encodeOutput: (output) => encodeRpcOutputJsonWithLuthor<MessageDto>(
        output: output,
        method: 'hello.plaintext',
        toJson: (output) => output.toJson(),
        validateJson: $MessageDtoSchema.validate,
      ),
      metadata: metadataRegistry['hello.plaintext']!,

      handler: (context, input) => container.helloController.plaintext(context),
    ),
    RpcUnaryProcedure<Null, MessageDto>(
      method: 'hello.headers',
      decodeInput: (rawInput) =>
          expectNoRpcInput(rawInput, context: 'RPC method "hello.headers"'),
      encodeOutput: (output) => encodeRpcOutputJsonWithLuthor<MessageDto>(
        output: output,
        method: 'hello.headers',
        toJson: (output) => output.toJson(),
        validateJson: $MessageDtoSchema.validate,
      ),
      metadata: metadataRegistry['hello.headers']!,

      handler: (context, input) => container.helloController.headers(context),
    ),
  ]);
}

RpcProcedureRegistry _$createHelloModuleProcedureRegistry() =>
    _$createHelloModuleProcedureRegistryFromContainer(
      _$createHelloModuleContainer(),
    );

RpcProcedureRegistry dartOrpcCreateHelloModuleProcedureRegistry() =>
    _$createHelloModuleProcedureRegistry();

({RpcProcedureRegistry procedures, RestRouteRegistry restRoutes})
_$createHelloModuleRuntime() {
  final container = _$createHelloModuleContainer();
  return (
    procedures: _$createHelloModuleProcedureRegistryFromContainer(container),
    restRoutes: _$createHelloModuleRestRouteRegistryFromContainer(container),
  );
}

({RpcProcedureRegistry procedures, RestRouteRegistry restRoutes})
dartOrpcCreateHelloModuleRuntime() => _$createHelloModuleRuntime();

RestRouteRegistry _$createHelloModuleRestRouteRegistryFromContainer(
  _$HelloModuleContainer container,
) {
  final metadataRegistry = _$helloModuleProcedureMetadata;
  return RestRouteRegistry([
    RestUnaryRoute(
      method: 'GET',
      path: '/plaintext',
      handler: (context, request, pathParameters) {
        final output = container.helloController.plaintext(context);
        return encodeRpcOutputJsonWithLuthor<MessageDto>(
          output: output,
          method: 'hello.plaintext',
          toJson: (output) => output.toJson(),
          validateJson: $MessageDtoSchema.validate,
        );
      },
      metadata: metadataRegistry['hello.plaintext']!,
    ),
    RestUnaryRoute(
      method: 'GET',
      path: '/headers',
      handler: (context, request, pathParameters) {
        final output = container.helloController.headers(context);
        return encodeRpcOutputJsonWithLuthor<MessageDto>(
          output: output,
          method: 'hello.headers',
          toJson: (output) => output.toJson(),
          validateJson: $MessageDtoSchema.validate,
        );
      },
      metadata: metadataRegistry['hello.headers']!,
    ),
  ]);
}

RestRouteRegistry _$createHelloModuleRestRouteRegistry() =>
    _$createHelloModuleRestRouteRegistryFromContainer(
      _$createHelloModuleContainer(),
    );

RestRouteRegistry dartOrpcCreateHelloModuleRestRouteRegistry() =>
    _$createHelloModuleRestRouteRegistry();

final ProcedureMetadataRegistry _$helloModuleProcedureMetadata =
    ProcedureMetadataRegistry([
      const ProcedureMetadata(
        rpcMethod: 'hello.plaintext',
        controllerNamespace: 'hello',
        methodName: 'plaintext',
        path: RestProcedureMetadata(method: 'GET', path: '/plaintext'),
        outputTypeCode: 'MessageDto',
      ),
      const ProcedureMetadata(
        rpcMethod: 'hello.headers',
        controllerNamespace: 'hello',
        methodName: 'headers',
        path: RestProcedureMetadata(method: 'GET', path: '/headers'),
        outputTypeCode: 'MessageDto',
      ),
    ]);

ProcedureMetadataRegistry _$createHelloModuleProcedureMetadataRegistry() =>
    _$helloModuleProcedureMetadata;

ProcedureMetadataRegistry
dartOrpcCreateHelloModuleProcedureMetadataRegistry() =>
    _$createHelloModuleProcedureMetadataRegistry();

JsonObject _$createHelloModuleOpenApiDocument({
  OpenApiDocumentOptions? options,
}) {
  final effectiveOptions = options ?? const OpenApiDocumentOptions();
  return createOpenApiDocument(
    title: effectiveOptions.title ?? 'Hello API',
    version: effectiveOptions.version,
    description: effectiveOptions.description,
    servers: effectiveOptions.servers,
    procedures: _$createHelloModuleProcedureMetadataRegistry(),
    schemas: _$createHelloModuleDtoSchemaRegistry(),
  );
}

JsonObject dartOrpcCreateHelloModuleOpenApiDocument({
  OpenApiDocumentOptions? options,
}) => _$createHelloModuleOpenApiDocument(options: options);

RpcHttpApp _$buildHelloModuleRpcApp({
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
  RpcObserver? observer,
}) {
  final effectiveOpenApi = openApi ?? const OpenApiDocumentOptions();
  final effectiveDocs = docs ?? const RpcHttpDocsOptions();
  final effectiveOpenApiTitle = effectiveOpenApi.title ?? 'Hello API';
  final effectiveOpenApiPath = effectiveDocs.openApiPath;
  final container = _$createHelloModuleContainer();
  final procedures = _$createHelloModuleProcedureRegistryFromContainer(
    container,
  );
  final restRoutes = _$createHelloModuleRestRouteRegistryFromContainer(
    container,
  );
  return RpcHttpApp(
    procedures: procedures,
    restRoutes: restRoutes,
    onClose: container.dispose,
    openApiDocument: _$createHelloModuleOpenApiDocument(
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

RpcHttpApp dartOrpcBuildHelloModuleRpcApp({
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
  RpcObserver? observer,
}) => _$buildHelloModuleRpcApp(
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
  observer: observer,
);

DtoSchemaRegistry _$createHelloModuleLocalDtoSchemaRegistry() {
  return DtoSchemaRegistry(const [
    DtoSchemaMetadata(
      name: 'MessageDto',
      fields: [DtoFieldMetadata(wireName: 'message', type: DtoStringType())],
    ),
  ]);
}

DtoSchemaRegistry dartOrpcCreateHelloModuleLocalDtoSchemaRegistry() =>
    _$createHelloModuleLocalDtoSchemaRegistry();

DtoSchemaRegistry _$createHelloModuleDtoSchemaRegistry() {
  return DtoSchemaRegistry([
    ..._$createHelloModuleLocalDtoSchemaRegistry().schemas,
  ]);
}

DtoSchemaRegistry dartOrpcCreateHelloModuleDtoSchemaRegistry() =>
    _$createHelloModuleDtoSchemaRegistry();

class HelloClientRoot {
  HelloClientRoot({required RpcClientTransports transports})
    : _transports = transports;

  final RpcClientTransports _transports;

  late final hello = HelloClient(_transports);
}

class HelloClient {
  HelloClient(this._transports);

  final RpcClientTransports _transports;

  Future<MessageDto> plaintext() {
    return RpcCaller(
      _transports.requireUnary('hello.plaintext'),
    ).call<MessageDto>(
      method: 'hello.plaintext',
      options: null,
      decode: (json) => MessageDto.fromJson(
        Map<String, dynamic>.from(
          expectJsonObject(json, context: 'RPC response for "hello.plaintext"'),
        ),
      ),
    );
  }

  Future<MessageDto> headers() {
    return RpcCaller(
      _transports.requireUnary('hello.headers'),
    ).call<MessageDto>(
      method: 'hello.headers',
      options: null,
      decode: (json) => MessageDto.fromJson(
        Map<String, dynamic>.from(
          expectJsonObject(json, context: 'RPC response for "hello.headers"'),
        ),
      ),
    );
  }
}

extension DartOrpcHelloModuleGenerated on HelloModule {
  RpcProcedureRegistry procedureRegistry() =>
      dartOrpcCreateHelloModuleProcedureRegistry();
  RestRouteRegistry restRouteRegistry() =>
      dartOrpcCreateHelloModuleRestRouteRegistry();
  ProcedureMetadataRegistry procedureMetadata() =>
      dartOrpcCreateHelloModuleProcedureMetadataRegistry();
  DtoSchemaRegistry dtoSchemaRegistry() =>
      dartOrpcCreateHelloModuleDtoSchemaRegistry();
  JsonObject openApiDocument({OpenApiDocumentOptions? options}) =>
      dartOrpcCreateHelloModuleOpenApiDocument(options: options);
  RpcHttpApp buildRpcApp({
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
    RpcObserver? observer,
  }) => dartOrpcBuildHelloModuleRpcApp(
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
    observer: observer,
  );
  HelloClientRoot createClient({required RpcClientTransports transports}) =>
      HelloClientRoot(transports: transports);
}
