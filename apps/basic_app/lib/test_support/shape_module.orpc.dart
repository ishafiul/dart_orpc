// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// **************************************************************************
// RpcModuleGenerator
// **************************************************************************

// ignore_for_file: unnecessary_import

export 'package:basic_app/test_support/shape_module.dart';

import 'package:basic_app/test_support/shape_module.dart';
import 'package:dart_orpc/dart_orpc.dart';

class _$ShapeModuleContainer {
  _$ShapeModuleContainer(this._scope, {required this.shapeController});

  final RpcProviderScope _scope;

  final ShapeController shapeController;

  /// Disposes what the container built, in reverse build order.
  Future<void> dispose() => _scope.dispose();
}

Future<_$ShapeModuleContainer> _$createShapeModuleContainer() =>
    RpcProviderScope.build((scope) async {
      final shapeController = await scope.own(ShapeController());
      return _$ShapeModuleContainer(scope, shapeController: shapeController);
    });

RpcProcedureRegistry _$createShapeModuleProcedureRegistryFromContainer(
  _$ShapeModuleContainer container,
) {
  final metadataRegistry = _$shapeModuleProcedureMetadata;
  return RpcProcedureRegistry([
    RpcUnaryProcedure<Shape, double>(
      method: 'shape.area',
      decodeInput: (rawInput) => decodeRpcInputWithLuthor<Shape>(
        rawInput: rawInput,
        method: 'shape.area',
        validate: (json) => _$shapeModuleDtoValidators.validate(
          'Shape',
          json,
          fromJson: (json) =>
              Shape.fromJson(expectJsonObject(json, context: 'shape.area')),
        ),
      ),
      encodeOutput: (output) => output,
      metadata: metadataRegistry['shape.area']!,

      handler: (context, input) => container.shapeController.area(input),
    ),
    RpcUnaryProcedure<Shape, Shape>(
      method: 'shape.scale',
      decodeInput: (rawInput) => decodeRpcInputWithLuthor<Shape>(
        rawInput: rawInput,
        method: 'shape.scale',
        validate: (json) => _$shapeModuleDtoValidators.validate(
          'Shape',
          json,
          fromJson: (json) =>
              Shape.fromJson(expectJsonObject(json, context: 'shape.scale')),
        ),
      ),
      encodeOutput: (output) => encodeRpcOutputJsonWithLuthor<Shape>(
        output: output,
        method: 'shape.scale',
        toJson: (output) => output.toJson(),
        validateJson: (json) =>
            _$shapeModuleDtoValidators.validateJson('Shape', json),
      ),
      metadata: metadataRegistry['shape.scale']!,

      handler: (context, input) => container.shapeController.scale(input),
    ),
    RpcUnaryProcedure<Null, CursorPage<Shape>>(
      method: 'shape.catalog',
      decodeInput: (rawInput) =>
          expectNoRpcInput(rawInput, context: 'RPC method "shape.catalog"'),
      encodeOutput: (output) =>
          encodeRpcOutputJsonWithLuthor<CursorPage<Shape>>(
            output: output,
            method: 'shape.catalog',
            toJson: (output) => output.toJson((item) => item.toJson()),
            validateJson: (json) => _$shapeModuleDtoValidators.validateJson(
              'CursorPageShape',
              json,
            ),
          ),
      metadata: metadataRegistry['shape.catalog']!,

      handler: (context, input) => container.shapeController.catalog(),
    ),
    RpcUnaryProcedure<Shape, Shape?>(
      method: 'shape.match',
      decodeInput: (rawInput) => decodeRpcInputWithLuthor<Shape>(
        rawInput: rawInput,
        method: 'shape.match',
        validate: (json) => _$shapeModuleDtoValidators.validate(
          'Shape',
          json,
          fromJson: (json) =>
              Shape.fromJson(expectJsonObject(json, context: 'shape.match')),
        ),
      ),
      encodeOutput: (output) => output == null
          ? null
          : encodeRpcOutputJsonWithLuthor<Shape>(
              output: output,
              method: 'shape.match',
              toJson: (output) => output.toJson(),
              validateJson: (json) =>
                  _$shapeModuleDtoValidators.validateJson('Shape', json),
            ),
      metadata: metadataRegistry['shape.match']!,

      handler: (context, input) => container.shapeController.match(input),
    ),
    RpcUnaryProcedure<Null, Shape>(
      method: 'shape.broken',
      decodeInput: (rawInput) =>
          expectNoRpcInput(rawInput, context: 'RPC method "shape.broken"'),
      encodeOutput: (output) => encodeRpcOutputJsonWithLuthor<Shape>(
        output: output,
        method: 'shape.broken',
        toJson: (output) => output.toJson(),
        validateJson: (json) =>
            _$shapeModuleDtoValidators.validateJson('Shape', json),
      ),
      metadata: metadataRegistry['shape.broken']!,

      handler: (context, input) => container.shapeController.broken(),
    ),
  ]);
}

/// Builds the providers and returns the procedures; nothing disposes
/// the providers. Use `buildRpcApp`, whose `close` does, to manage them.
Future<RpcProcedureRegistry> _$createShapeModuleProcedureRegistry() async =>
    _$createShapeModuleProcedureRegistryFromContainer(
      await _$createShapeModuleContainer(),
    );

Future<RpcProcedureRegistry> dartOrpcCreateShapeModuleProcedureRegistry() =>
    _$createShapeModuleProcedureRegistry();

Future<
  ({
    RpcProcedureRegistry procedures,
    RestRouteRegistry restRoutes,
    Future<void> Function() dispose,
  })
>
_$createShapeModuleRuntime() async {
  final container = await _$createShapeModuleContainer();
  return (
    procedures: _$createShapeModuleProcedureRegistryFromContainer(container),
    restRoutes: _$createShapeModuleRestRouteRegistryFromContainer(container),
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
dartOrpcCreateShapeModuleRuntime() => _$createShapeModuleRuntime();

RestRouteRegistry _$createShapeModuleRestRouteRegistryFromContainer(
  _$ShapeModuleContainer container,
) {
  final metadataRegistry = _$shapeModuleProcedureMetadata;
  return RestRouteRegistry([
    RestUnaryRoute.withInput<Shape>(
      method: 'POST',
      path: '/shapes/area',
      decodeInput: (request, pathParameters) {
        final rawInput = decodeRestRpcInputBody(
          request,
          route: 'POST /shapes/area',
          parameterName: 'shape',
        );
        final shape = ((rawInput) => decodeRpcInputWithLuthor<Shape>(
          rawInput: rawInput,
          method: 'shape.area',
          validate: (json) => _$shapeModuleDtoValidators.validate(
            'Shape',
            json,
            fromJson: (json) =>
                Shape.fromJson(expectJsonObject(json, context: 'shape.area')),
          ),
        ))(rawInput);
        return shape;
      },
      handler: (context, request, pathParameters, shape) {
        final output = container.shapeController.area(shape);
        return output;
      },
      metadata: metadataRegistry['shape.area']!,
    ),
    RestUnaryRoute.withInput<Shape>(
      method: 'POST',
      path: '/shapes/scale',
      decodeInput: (request, pathParameters) {
        final rawInput = decodeRestRpcInputBody(
          request,
          route: 'POST /shapes/scale',
          parameterName: 'shape',
        );
        final shape = ((rawInput) => decodeRpcInputWithLuthor<Shape>(
          rawInput: rawInput,
          method: 'shape.scale',
          validate: (json) => _$shapeModuleDtoValidators.validate(
            'Shape',
            json,
            fromJson: (json) =>
                Shape.fromJson(expectJsonObject(json, context: 'shape.scale')),
          ),
        ))(rawInput);
        return shape;
      },
      handler: (context, request, pathParameters, shape) {
        final output = container.shapeController.scale(shape);
        return encodeRpcOutputJsonWithLuthor<Shape>(
          output: output,
          method: 'shape.scale',
          toJson: (output) => output.toJson(),
          validateJson: (json) =>
              _$shapeModuleDtoValidators.validateJson('Shape', json),
        );
      },
      metadata: metadataRegistry['shape.scale']!,
    ),
    RestUnaryRoute(
      method: 'GET',
      path: '/shapes',
      handler: (context, request, pathParameters) {
        final output = container.shapeController.catalog();
        return encodeRpcOutputJsonWithLuthor<CursorPage<Shape>>(
          output: output,
          method: 'shape.catalog',
          toJson: (output) => output.toJson((item) => item.toJson()),
          validateJson: (json) =>
              _$shapeModuleDtoValidators.validateJson('CursorPageShape', json),
        );
      },
      metadata: metadataRegistry['shape.catalog']!,
    ),
    RestUnaryRoute.withInput<Shape>(
      method: 'POST',
      path: '/shapes/match',
      decodeInput: (request, pathParameters) {
        final rawInput = decodeRestRpcInputBody(
          request,
          route: 'POST /shapes/match',
          parameterName: 'shape',
        );
        final shape = ((rawInput) => decodeRpcInputWithLuthor<Shape>(
          rawInput: rawInput,
          method: 'shape.match',
          validate: (json) => _$shapeModuleDtoValidators.validate(
            'Shape',
            json,
            fromJson: (json) =>
                Shape.fromJson(expectJsonObject(json, context: 'shape.match')),
          ),
        ))(rawInput);
        return shape;
      },
      handler: (context, request, pathParameters, shape) async {
        final output = await container.shapeController.match(shape);
        return output == null
            ? null
            : encodeRpcOutputJsonWithLuthor<Shape>(
                output: output,
                method: 'shape.match',
                toJson: (output) => output.toJson(),
                validateJson: (json) =>
                    _$shapeModuleDtoValidators.validateJson('Shape', json),
              );
      },
      metadata: metadataRegistry['shape.match']!,
    ),
  ]);
}

/// Builds the providers and returns the REST routes; nothing disposes
/// the providers. Use `buildRpcApp`, whose `close` does, to manage them.
Future<RestRouteRegistry> _$createShapeModuleRestRouteRegistry() async =>
    _$createShapeModuleRestRouteRegistryFromContainer(
      await _$createShapeModuleContainer(),
    );

Future<RestRouteRegistry> dartOrpcCreateShapeModuleRestRouteRegistry() =>
    _$createShapeModuleRestRouteRegistry();

final ProcedureMetadataRegistry _$shapeModuleProcedureMetadata =
    ProcedureMetadataRegistry([
      const ProcedureMetadata(
        rpcMethod: 'shape.area',
        controllerNamespace: 'shape',
        methodName: 'area',
        path: RestProcedureMetadata(method: 'POST', path: '/shapes/area'),
        inputTypeCode: 'Shape',
        outputTypeCode: 'double',
        description: 'The area of a shape.',
        parameters: [
          ProcedureParameterMetadata(
            parameterName: 'shape',
            wireName: 'shape',
            source: ProcedureParameterSourceKind.body,
            typeCode: 'Shape',
          ),
        ],
      ),
      const ProcedureMetadata(
        rpcMethod: 'shape.scale',
        controllerNamespace: 'shape',
        methodName: 'scale',
        path: RestProcedureMetadata(method: 'POST', path: '/shapes/scale'),
        inputTypeCode: 'Shape',
        outputTypeCode: 'Shape',
        description: 'The shape at twice its size.',
        parameters: [
          ProcedureParameterMetadata(
            parameterName: 'shape',
            wireName: 'shape',
            source: ProcedureParameterSourceKind.body,
            typeCode: 'Shape',
          ),
        ],
      ),
      const ProcedureMetadata(
        rpcMethod: 'shape.catalog',
        controllerNamespace: 'shape',
        methodName: 'catalog',
        path: RestProcedureMetadata(method: 'GET', path: '/shapes'),
        outputTypeCode: 'CursorPage<Shape>',
        description: 'The first page of the shape catalog.',
      ),
      const ProcedureMetadata(
        rpcMethod: 'shape.match',
        controllerNamespace: 'shape',
        methodName: 'match',
        path: RestProcedureMetadata(method: 'POST', path: '/shapes/match'),
        inputTypeCode: 'Shape',
        outputTypeCode: 'Shape?',
        description: 'The same shape from the catalog, or null.',
        parameters: [
          ProcedureParameterMetadata(
            parameterName: 'shape',
            wireName: 'shape',
            source: ProcedureParameterSourceKind.body,
            typeCode: 'Shape',
          ),
        ],
      ),
      const ProcedureMetadata(
        rpcMethod: 'shape.broken',
        controllerNamespace: 'shape',
        methodName: 'broken',
        outputTypeCode: 'Shape',
        description: 'A shape that breaks its schema.',
      ),
    ]);

ProcedureMetadataRegistry _$createShapeModuleProcedureMetadataRegistry() =>
    _$shapeModuleProcedureMetadata;

ProcedureMetadataRegistry
dartOrpcCreateShapeModuleProcedureMetadataRegistry() =>
    _$createShapeModuleProcedureMetadataRegistry();

JsonObject _$createShapeModuleOpenApiDocument({
  OpenApiDocumentOptions? options,
}) {
  final effectiveOptions = options ?? const OpenApiDocumentOptions();
  return createOpenApiDocument(
    title: effectiveOptions.title ?? 'Shape API',
    version: effectiveOptions.version,
    description: effectiveOptions.description,
    servers: effectiveOptions.servers,
    procedures: _$createShapeModuleProcedureMetadataRegistry(),
    schemas: _$createShapeModuleDtoSchemaRegistry(),
    strictSchemas: effectiveOptions.strictSchemas,
  );
}

JsonObject dartOrpcCreateShapeModuleOpenApiDocument({
  OpenApiDocumentOptions? options,
}) => _$createShapeModuleOpenApiDocument(options: options);

Future<RpcHttpApp> _$buildShapeModuleRpcApp({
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
  final effectiveOpenApiTitle = effectiveOpenApi.title ?? 'Shape API';
  final effectiveOpenApiPath = effectiveDocs.openApiPath;
  final container = await _$createShapeModuleContainer();
  final procedures = _$createShapeModuleProcedureRegistryFromContainer(
    container,
  );
  final restRoutes = _$createShapeModuleRestRouteRegistryFromContainer(
    container,
  );
  return RpcHttpApp(
    procedures: procedures,
    restRoutes: restRoutes,
    onClose: container.dispose,
    openApiDocument: _$createShapeModuleOpenApiDocument(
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
      procedures: _$createShapeModuleProcedureMetadataRegistry(),
      dtoSchemas: _$createShapeModuleDtoSchemaRegistry(),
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

Future<RpcHttpApp> dartOrpcBuildShapeModuleRpcApp({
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
}) => _$buildShapeModuleRpcApp(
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

DtoSchemaRegistry _$createShapeModuleLocalDtoSchemaRegistry() {
  return DtoSchemaRegistry(const [
    DtoSchemaMetadata(
      name: 'Circle',
      fields: [
        DtoFieldMetadata(wireName: 'kind', type: DtoEnumType(['circle'])),
        DtoFieldMetadata(
          wireName: 'radius',
          type: DtoNumberType(),
          constraints: DtoFieldConstraints(min: 0),
        ),
      ],
    ),
    DtoSchemaMetadata(
      name: 'CursorPageShape',
      typeCode: 'CursorPage<Shape>',
      fields: [
        DtoFieldMetadata(
          wireName: 'items',
          type: DtoListType(DtoObjectType('Shape')),
        ),
        DtoFieldMetadata(
          wireName: 'nextCursor',
          type: DtoStringType(),
          nullable: true,
          required: false,
        ),
      ],
    ),
    DtoSchemaMetadata(
      name: 'Rectangle',
      fields: [
        DtoFieldMetadata(wireName: 'kind', type: DtoEnumType(['rectangle'])),
        DtoFieldMetadata(
          wireName: 'width',
          type: DtoNumberType(),
          constraints: DtoFieldConstraints(min: 0),
        ),
        DtoFieldMetadata(
          wireName: 'height',
          type: DtoNumberType(),
          constraints: DtoFieldConstraints(min: 0),
        ),
      ],
    ),
    DtoSchemaMetadata.union(
      name: 'Shape',
      union: DtoUnionMetadata(
        discriminator: 'kind',
        variants: [
          DtoUnionVariant(value: 'circle', component: 'Circle'),
          DtoUnionVariant(value: 'rectangle', component: 'Rectangle'),
        ],
      ),
    ),
  ]);
}

DtoSchemaRegistry dartOrpcCreateShapeModuleLocalDtoSchemaRegistry() =>
    _$createShapeModuleLocalDtoSchemaRegistry();

DtoSchemaRegistry _$createShapeModuleDtoSchemaRegistry() {
  return DtoSchemaRegistry([
    ..._$createShapeModuleLocalDtoSchemaRegistry().schemas,
  ]);
}

DtoSchemaRegistry dartOrpcCreateShapeModuleDtoSchemaRegistry() =>
    _$createShapeModuleDtoSchemaRegistry();

final LuthorDtoValidators _$shapeModuleDtoValidators = LuthorDtoValidators(
  _$createShapeModuleDtoSchemaRegistry(),
);

class ShapeClientRoot {
  ShapeClientRoot({required RpcClientTransports transports})
    : _transports = transports;

  final RpcClientTransports _transports;

  late final shape = ShapeClient(_transports);
}

class ShapeClient {
  ShapeClient(this._transports);

  final RpcClientTransports _transports;

  Future<double> area(Shape shape) {
    return RpcCaller(_transports.requireUnary('shape.area')).call<double>(
      method: 'shape.area',
      input: shape.toJson(),
      options: null,
      decode: (json) => (json as num).toDouble(),
    );
  }

  Future<Shape> scale(Shape shape) {
    return RpcCaller(_transports.requireUnary('shape.scale')).call<Shape>(
      method: 'shape.scale',
      input: shape.toJson(),
      options: null,
      decode: (json) => Shape.fromJson(
        expectJsonObject(json, context: 'RPC response for "shape.scale"'),
      ),
    );
  }

  Future<CursorPage<Shape>> catalog() {
    return RpcCaller(
      _transports.requireUnary('shape.catalog'),
    ).call<CursorPage<Shape>>(
      method: 'shape.catalog',
      options: null,
      decode: (json) => CursorPage<Shape>.fromJson(
        expectJsonObject(json, context: 'RPC response for "shape.catalog"'),
        (json) => Shape.fromJson(
          expectJsonObject(json, context: 'RPC response for "shape.catalog"'),
        ),
      ),
    );
  }

  Future<Shape?> match(Shape shape) {
    return RpcCaller(_transports.requireUnary('shape.match')).call<Shape?>(
      method: 'shape.match',
      input: shape.toJson(),
      options: null,
      decode: (json) => json == null
          ? null
          : Shape.fromJson(
              expectJsonObject(json, context: 'RPC response for "shape.match"'),
            ),
    );
  }

  Future<Shape> broken() {
    return RpcCaller(_transports.requireUnary('shape.broken')).call<Shape>(
      method: 'shape.broken',
      options: null,
      decode: (json) => Shape.fromJson(
        expectJsonObject(json, context: 'RPC response for "shape.broken"'),
      ),
    );
  }
}

extension DartOrpcShapeModuleGenerated on ShapeModule {
  Future<RpcProcedureRegistry> procedureRegistry() =>
      dartOrpcCreateShapeModuleProcedureRegistry();
  Future<RestRouteRegistry> restRouteRegistry() =>
      dartOrpcCreateShapeModuleRestRouteRegistry();
  ProcedureMetadataRegistry procedureMetadata() =>
      dartOrpcCreateShapeModuleProcedureMetadataRegistry();
  DtoSchemaRegistry dtoSchemaRegistry() =>
      dartOrpcCreateShapeModuleDtoSchemaRegistry();
  JsonObject openApiDocument({OpenApiDocumentOptions? options}) =>
      dartOrpcCreateShapeModuleOpenApiDocument(options: options);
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
  }) => dartOrpcBuildShapeModuleRpcApp(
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
  ShapeClientRoot createClient({required RpcClientTransports transports}) =>
      ShapeClientRoot(transports: transports);
}
