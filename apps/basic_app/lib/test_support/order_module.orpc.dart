// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// **************************************************************************
// RpcModuleGenerator
// **************************************************************************

// ignore_for_file: unnecessary_import

export 'package:basic_app/test_support/order_module.dart';

import 'package:basic_app/test_support/order_module.dart';
import 'package:dart_orpc/dart_orpc.dart';

class _$OrderModuleContainer {
  _$OrderModuleContainer(this._scope, {required this.orderController});

  final RpcProviderScope _scope;

  final OrderController orderController;

  /// Disposes what the container built, in reverse build order.
  Future<void> dispose() => _scope.dispose();
}

Future<_$OrderModuleContainer> _$createOrderModuleContainer() =>
    RpcProviderScope.build((scope) async {
      final orderController = await scope.own(OrderController());
      return _$OrderModuleContainer(scope, orderController: orderController);
    });

RpcProcedureRegistry _$createOrderModuleProcedureRegistryFromContainer(
  _$OrderModuleContainer container,
) {
  final metadataRegistry = _$orderModuleProcedureMetadata;
  return RpcProcedureRegistry([
    RpcUnaryProcedure<PlaceOrderDto, String>(
      method: 'order.place',
      decodeInput: (rawInput) => decodeRpcInputWithLuthor<PlaceOrderDto>(
        rawInput: rawInput,
        method: 'order.place',
        validate: $PlaceOrderDtoValidate,
      ),
      encodeOutput: (output) => output,
      metadata: metadataRegistry['order.place']!,

      handler: (context, input) => container.orderController.place(input),
    ),
  ]);
}

/// Builds the providers and returns the procedures; nothing disposes
/// the providers. Use `buildRpcApp`, whose `close` does, to manage them.
Future<RpcProcedureRegistry> _$createOrderModuleProcedureRegistry() async =>
    _$createOrderModuleProcedureRegistryFromContainer(
      await _$createOrderModuleContainer(),
    );

Future<RpcProcedureRegistry> dartOrpcCreateOrderModuleProcedureRegistry() =>
    _$createOrderModuleProcedureRegistry();

Future<
  ({
    RpcProcedureRegistry procedures,
    RestRouteRegistry restRoutes,
    Future<void> Function() dispose,
  })
>
_$createOrderModuleRuntime() async {
  final container = await _$createOrderModuleContainer();
  return (
    procedures: _$createOrderModuleProcedureRegistryFromContainer(container),
    restRoutes: _$createOrderModuleRestRouteRegistryFromContainer(container),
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
dartOrpcCreateOrderModuleRuntime() => _$createOrderModuleRuntime();

RestRouteRegistry _$createOrderModuleRestRouteRegistryFromContainer(
  _$OrderModuleContainer container,
) {
  final metadataRegistry = _$orderModuleProcedureMetadata;
  return RestRouteRegistry([
    RestUnaryRoute.withInput<PlaceOrderDto>(
      method: 'POST',
      path: '/orders',
      decodeInput: (request, pathParameters) {
        final rawInput = decodeRestRpcInputBody(
          request,
          route: 'POST /orders',
          parameterName: 'input',
        );
        final input = ((rawInput) => decodeRpcInputWithLuthor<PlaceOrderDto>(
          rawInput: rawInput,
          method: 'order.place',
          validate: $PlaceOrderDtoValidate,
        ))(rawInput);
        return input;
      },
      handler: (context, request, pathParameters, input) {
        final output = container.orderController.place(input);
        return output;
      },
      metadata: metadataRegistry['order.place']!,
    ),
  ]);
}

/// Builds the providers and returns the REST routes; nothing disposes
/// the providers. Use `buildRpcApp`, whose `close` does, to manage them.
Future<RestRouteRegistry> _$createOrderModuleRestRouteRegistry() async =>
    _$createOrderModuleRestRouteRegistryFromContainer(
      await _$createOrderModuleContainer(),
    );

Future<RestRouteRegistry> dartOrpcCreateOrderModuleRestRouteRegistry() =>
    _$createOrderModuleRestRouteRegistry();

final ProcedureMetadataRegistry _$orderModuleProcedureMetadata =
    ProcedureMetadataRegistry([
      const ProcedureMetadata(
        rpcMethod: 'order.place',
        controllerNamespace: 'order',
        methodName: 'place',
        path: RestProcedureMetadata(method: 'POST', path: '/orders'),
        inputTypeCode: 'PlaceOrderDto',
        outputTypeCode: 'String',
        errors: [
          ProcedureErrorMetadata(
            RpcErrorCode('OUT_OF_STOCK', 409),
            detailsTypeCode: 'OutOfStock',
            message: 'The item is out of stock.',
          ),
          ProcedureErrorMetadata(
            RpcErrorCode('PAYMENT_DECLINED', 402),
            detailsTypeCode: 'PaymentDeclined',
            message: 'The payment was declined.',
          ),
          ProcedureErrorMetadata(RpcErrorCode('CART_LOCKED', 423)),
        ],
        parameters: [
          ProcedureParameterMetadata(
            parameterName: 'input',
            wireName: 'input',
            source: ProcedureParameterSourceKind.body,
            typeCode: 'PlaceOrderDto',
          ),
        ],
      ),
    ]);

ProcedureMetadataRegistry _$createOrderModuleProcedureMetadataRegistry() =>
    _$orderModuleProcedureMetadata;

ProcedureMetadataRegistry
dartOrpcCreateOrderModuleProcedureMetadataRegistry() =>
    _$createOrderModuleProcedureMetadataRegistry();

JsonObject _$createOrderModuleOpenApiDocument({
  OpenApiDocumentOptions? options,
}) {
  final effectiveOptions = options ?? const OpenApiDocumentOptions();
  return createOpenApiDocument(
    title: effectiveOptions.title ?? 'Order API',
    version: effectiveOptions.version,
    description: effectiveOptions.description,
    servers: effectiveOptions.servers,
    procedures: _$createOrderModuleProcedureMetadataRegistry(),
    schemas: _$createOrderModuleDtoSchemaRegistry(),
    strictSchemas: effectiveOptions.strictSchemas,
  );
}

JsonObject dartOrpcCreateOrderModuleOpenApiDocument({
  OpenApiDocumentOptions? options,
}) => _$createOrderModuleOpenApiDocument(options: options);

Future<RpcHttpApp> _$buildOrderModuleRpcApp({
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
  final effectiveOpenApiTitle = effectiveOpenApi.title ?? 'Order API';
  final effectiveOpenApiPath = effectiveDocs.openApiPath;
  final container = await _$createOrderModuleContainer();
  final procedures = _$createOrderModuleProcedureRegistryFromContainer(
    container,
  );
  final restRoutes = _$createOrderModuleRestRouteRegistryFromContainer(
    container,
  );
  return RpcHttpApp(
    procedures: procedures,
    restRoutes: restRoutes,
    onClose: container.dispose,
    openApiDocument: _$createOrderModuleOpenApiDocument(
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
      procedures: _$createOrderModuleProcedureMetadataRegistry(),
      dtoSchemas: _$createOrderModuleDtoSchemaRegistry(),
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

Future<RpcHttpApp> dartOrpcBuildOrderModuleRpcApp({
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
}) => _$buildOrderModuleRpcApp(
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

DtoSchemaRegistry _$createOrderModuleLocalDtoSchemaRegistry() {
  return DtoSchemaRegistry(const [
    DtoSchemaMetadata(
      name: 'OutOfStock',
      fields: [
        DtoFieldMetadata(wireName: 'sku', type: DtoStringType()),
        DtoFieldMetadata(wireName: 'available', type: DtoIntegerType()),
      ],
    ),
    DtoSchemaMetadata(
      name: 'PaymentDeclined',
      fields: [
        DtoFieldMetadata(wireName: 'reason', type: DtoStringType()),
        DtoFieldMetadata(
          wireName: 'retryable',
          type: DtoBooleanType(),
          required: false,
          defaultValue: false,
        ),
      ],
    ),
    DtoSchemaMetadata(
      name: 'PlaceOrderDto',
      fields: [
        DtoFieldMetadata(wireName: 'sku', type: DtoStringType()),
        DtoFieldMetadata(wireName: 'card', type: DtoStringType()),
      ],
    ),
  ]);
}

DtoSchemaRegistry dartOrpcCreateOrderModuleLocalDtoSchemaRegistry() =>
    _$createOrderModuleLocalDtoSchemaRegistry();

DtoSchemaRegistry _$createOrderModuleDtoSchemaRegistry() {
  return DtoSchemaRegistry([
    ..._$createOrderModuleLocalDtoSchemaRegistry().schemas,
  ]);
}

DtoSchemaRegistry dartOrpcCreateOrderModuleDtoSchemaRegistry() =>
    _$createOrderModuleDtoSchemaRegistry();

class OrderClientRoot {
  OrderClientRoot({required RpcClientTransports transports})
    : _transports = transports;

  final RpcClientTransports _transports;

  late final order = OrderClient(_transports);
}

class OrderClient {
  OrderClient(this._transports);

  final RpcClientTransports _transports;

  Future<String> place(PlaceOrderDto input) {
    return RpcCaller(_transports.requireUnary('order.place')).call<String>(
      method: 'order.place',
      input: input.toJson(),
      options: null,
      decode: (json) => json as String,
    );
  }
}

extension DartOrpcOrderModuleGenerated on OrderModule {
  Future<RpcProcedureRegistry> procedureRegistry() =>
      dartOrpcCreateOrderModuleProcedureRegistry();
  Future<RestRouteRegistry> restRouteRegistry() =>
      dartOrpcCreateOrderModuleRestRouteRegistry();
  ProcedureMetadataRegistry procedureMetadata() =>
      dartOrpcCreateOrderModuleProcedureMetadataRegistry();
  DtoSchemaRegistry dtoSchemaRegistry() =>
      dartOrpcCreateOrderModuleDtoSchemaRegistry();
  JsonObject openApiDocument({OpenApiDocumentOptions? options}) =>
      dartOrpcCreateOrderModuleOpenApiDocument(options: options);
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
  }) => dartOrpcBuildOrderModuleRpcApp(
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
  OrderClientRoot createClient({required RpcClientTransports transports}) =>
      OrderClientRoot(transports: transports);
}
