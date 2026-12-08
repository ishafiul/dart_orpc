// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// **************************************************************************
// RpcModuleGenerator
// **************************************************************************

// ignore_for_file: unnecessary_import

export 'package:plaintext_dart_orpc_server/hello.dart';
export 'package:plaintext_dart_orpc_server/workloads.dart';

import 'package:dart_orpc/dart_orpc.dart';
import 'package:plaintext_dart_orpc_server/hello.dart';
import 'package:plaintext_dart_orpc_server/workloads.dart';

class _$HelloModuleContainer {
  _$HelloModuleContainer({
    required this.workloadService,
    required this.helloController,
    required this.workloadController,
  });

  final WorkloadService workloadService;

  final HelloController helloController;

  final WorkloadController workloadController;

  Future<void> dispose() => disposeRpcProviders([
    workloadController,
    helloController,
    workloadService,
  ]);
}

_$HelloModuleContainer _$createHelloModuleContainer() {
  final workloadService = WorkloadService();

  final helloController = HelloController();

  final workloadController = WorkloadController(workloadService);

  return _$HelloModuleContainer(
    workloadService: workloadService,
    helloController: helloController,
    workloadController: workloadController,
  );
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
    RpcUnaryProcedure<CatalogQueryDto, CatalogResponseDto>(
      method: 'workload.catalog',
      decodeInput: (rawInput) => decodeRpcInputWithLuthor<CatalogQueryDto>(
        rawInput: rawInput,
        method: 'workload.catalog',
        validate: $CatalogQueryDtoValidate,
      ),
      encodeOutput: (output) => output.toJson(),
      metadata: metadataRegistry['workload.catalog']!,

      handler: (context, input) => container.workloadController.catalog(input),
    ),
    RpcUnaryProcedure<CheckoutInputDto, CheckoutResponseDto>(
      method: 'workload.checkout',
      decodeInput: (rawInput) => decodeRpcInputWithLuthor<CheckoutInputDto>(
        rawInput: rawInput,
        method: 'workload.checkout',
        validate: $CheckoutInputDtoValidate,
      ),
      encodeOutput: (output) => output.toJson(),
      metadata: metadataRegistry['workload.checkout']!,

      handler: (context, input) => container.workloadController.checkout(input),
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
    RestUnaryRoute(
      method: 'GET',
      path: '/catalog',
      handler: (context, request, pathParameters) {
        final rawInput = <String, Object?>{};
        rawInput['category'] = decodeRestScalarParameter<String>(
          rawValue: request.queryParameters['category'],
          source: 'query parameter',
          name: 'category',
          route: 'GET /catalog',
        );
        rawInput['page'] = decodeRestScalarParameter<int>(
          rawValue: request.queryParameters['page'],
          source: 'query parameter',
          name: 'page',
          route: 'GET /catalog',
        );
        rawInput['limit'] = decodeRestScalarParameter<int>(
          rawValue: request.queryParameters['limit'],
          source: 'query parameter',
          name: 'limit',
          route: 'GET /catalog',
        );
        final input = ((rawInput) => decodeRpcInputWithLuthor<CatalogQueryDto>(
          rawInput: rawInput,
          method: 'workload.catalog',
          validate: $CatalogQueryDtoValidate,
        ))(rawInput);
        final output = container.workloadController.catalog(input);
        return output.toJson();
      },
      metadata: metadataRegistry['workload.catalog']!,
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
          method: 'workload.checkout',
          validate: $CheckoutInputDtoValidate,
        ))(rawInput);
        final output = container.workloadController.checkout(input);
        return output.toJson();
      },
      metadata: metadataRegistry['workload.checkout']!,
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
      const ProcedureMetadata(
        rpcMethod: 'workload.catalog',
        controllerNamespace: 'workload',
        methodName: 'catalog',
        path: RestProcedureMetadata(method: 'GET', path: '/catalog'),
        inputTypeCode: 'CatalogQueryDto',
        outputTypeCode: 'CatalogResponseDto',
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
        rpcMethod: 'workload.checkout',
        controllerNamespace: 'workload',
        methodName: 'checkout',
        path: RestProcedureMetadata(method: 'POST', path: '/checkout'),
        inputTypeCode: 'CheckoutInputDto',
        outputTypeCode: 'CheckoutResponseDto',
        parameters: [
          ProcedureParameterMetadata(
            parameterName: 'input',
            wireName: 'input',
            source: ProcedureParameterSourceKind.body,
            typeCode: 'CheckoutInputDto',
          ),
        ],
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
  late final workload = WorkloadClient(_transports);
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

class WorkloadClient {
  WorkloadClient(this._transports);

  final RpcClientTransports _transports;

  Future<CatalogResponseDto> catalog(CatalogQueryDto input) {
    return RpcCaller(_transports.requireUnary('workload.catalog'))
        .call<CatalogResponseDto>(
          method: 'workload.catalog',
          input: input.toJson(),
          options: null,
          decode: (json) => CatalogResponseDto.fromJson(
            Map<String, dynamic>.from(
              expectJsonObject(
                json,
                context: 'RPC response for "workload.catalog"',
              ),
            ),
          ),
        );
  }

  Future<CheckoutResponseDto> checkout(CheckoutInputDto input) {
    return RpcCaller(_transports.requireUnary('workload.checkout'))
        .call<CheckoutResponseDto>(
          method: 'workload.checkout',
          input: input.toJson(),
          options: null,
          decode: (json) => CheckoutResponseDto.fromJson(
            Map<String, dynamic>.from(
              expectJsonObject(
                json,
                context: 'RPC response for "workload.checkout"',
              ),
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
