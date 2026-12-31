// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// **************************************************************************
// RpcModuleGenerator
// **************************************************************************

// ignore_for_file: unnecessary_import

export 'package:basic_app/test_support/note_module.dart';

import 'package:basic_app/test_support/note_module.dart';
import 'package:dart_orpc/dart_orpc.dart';

/// Replacements for the providers of an app built from
/// [NoteModule], for tests.
///
/// Each field that is set replaces that provider for everything
/// that depends on it. The app does not build, initialize or
/// dispose a replacement: whoever passes it owns it.
final class NoteModuleOverrides {
  const NoteModuleOverrides({this.noteOwnerGuard});

  final NoteOwnerGuard? noteOwnerGuard;
}

class _$NoteModuleContainer {
  _$NoteModuleContainer(
    this._scope, {
    required this.noteOwnerGuard,
    required this.noteController,
  });

  final RpcProviderScope _scope;

  final NoteOwnerGuard noteOwnerGuard;

  final NoteController noteController;

  /// Disposes what the container built, in reverse build order.
  Future<void> dispose() => _scope.dispose();
}

Future<_$NoteModuleContainer> _$createNoteModuleContainer({
  NoteModuleOverrides overrides = const NoteModuleOverrides(),
}) => RpcProviderScope.build((scope) async {
  final noteOwnerGuard =
      overrides.noteOwnerGuard ?? await scope.own(NoteOwnerGuard());
  final noteController = await scope.own(NoteController());
  return _$NoteModuleContainer(
    scope,
    noteOwnerGuard: noteOwnerGuard,
    noteController: noteController,
  );
});

RpcProcedureRegistry _$createNoteModuleProcedureRegistryFromContainer(
  _$NoteModuleContainer container,
) {
  final metadataRegistry = _$noteModuleProcedureMetadata;
  return RpcProcedureRegistry([
    RpcUnaryProcedure<NoteOwnerDto, String>(
      method: 'note.read',
      decodeInput: (rawInput) => decodeRpcInputWithLuthor<NoteOwnerDto>(
        rawInput: rawInput,
        method: 'note.read',
        validate: $NoteOwnerDtoValidate,
      ),
      encodeOutput: (output) => output,
      metadata: metadataRegistry['note.read']!,
      guards: [container.noteOwnerGuard],

      handler: (context, input) => container.noteController.read(input),
    ),
    RpcUnaryProcedure<NoteOwnerDto, String>(
      method: 'note.replace',
      decodeInput: (rawInput) => decodeRpcInputWithLuthor<NoteOwnerDto>(
        rawInput: rawInput,
        method: 'note.replace',
        validate: $NoteOwnerDtoValidate,
      ),
      encodeOutput: (output) => output,
      metadata: metadataRegistry['note.replace']!,
      guards: [container.noteOwnerGuard],

      handler: (context, input) => container.noteController.replace(input),
    ),
    RpcUnaryProcedure<NoteOwnerDto, NoteOwnerDto?>(
      method: 'note.owner',
      decodeInput: (rawInput) => decodeRpcInputWithLuthor<NoteOwnerDto>(
        rawInput: rawInput,
        method: 'note.owner',
        validate: $NoteOwnerDtoValidate,
      ),
      encodeOutput: (output) => output == null
          ? null
          : encodeRpcOutputJsonWithLuthor<NoteOwnerDto>(
              output: output,
              method: 'note.owner',
              toJson: (output) => output.toJson(),
              validateJson: $NoteOwnerDtoSchema.validate,
            ),
      metadata: metadataRegistry['note.owner']!,
      guards: [container.noteOwnerGuard],

      handler: (context, input) => container.noteController.owner(input),
    ),
    RpcStreamProcedure<NoteOwnerDto, String>(
      method: 'note.watch',
      decodeInput: (rawInput) => decodeRpcInputWithLuthor<NoteOwnerDto>(
        rawInput: rawInput,
        method: 'note.watch',
        validate: $NoteOwnerDtoValidate,
      ),
      encodeOutput: (output) => output,
      metadata: metadataRegistry['note.watch']!,
      guards: [container.noteOwnerGuard],

      handler: (context, input) => container.noteController.watch(input),
    ),
  ]);
}

/// Builds the providers and returns the procedures; nothing disposes
/// the providers. Use `buildRpcApp`, whose `close` does, to manage them.
Future<RpcProcedureRegistry> _$createNoteModuleProcedureRegistry({
  NoteModuleOverrides overrides = const NoteModuleOverrides(),
}) async => _$createNoteModuleProcedureRegistryFromContainer(
  await _$createNoteModuleContainer(overrides: overrides),
);

Future<RpcProcedureRegistry> dartOrpcCreateNoteModuleProcedureRegistry({
  NoteModuleOverrides overrides = const NoteModuleOverrides(),
}) => _$createNoteModuleProcedureRegistry(overrides: overrides);

Future<
  ({
    RpcProcedureRegistry procedures,
    RestRouteRegistry restRoutes,
    Future<void> Function() dispose,
  })
>
_$createNoteModuleRuntime({
  NoteModuleOverrides overrides = const NoteModuleOverrides(),
}) async {
  final container = await _$createNoteModuleContainer(overrides: overrides);
  return (
    procedures: _$createNoteModuleProcedureRegistryFromContainer(container),
    restRoutes: _$createNoteModuleRestRouteRegistryFromContainer(container),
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
dartOrpcCreateNoteModuleRuntime({
  NoteModuleOverrides overrides = const NoteModuleOverrides(),
}) => _$createNoteModuleRuntime(overrides: overrides);

RestRouteRegistry _$createNoteModuleRestRouteRegistryFromContainer(
  _$NoteModuleContainer container,
) {
  final metadataRegistry = _$noteModuleProcedureMetadata;
  return RestRouteRegistry([
    RestUnaryRoute.withInput<NoteOwnerDto>(
      method: 'GET',
      path: '/notes/:owner',
      decodeInput: (request, pathParameters) {
        final rawInput = <String, Object?>{};
        rawInput['owner'] = decodeRestValue(
          rawValue: pathParameters['owner'],
          codec: RestValueCodec.string,
          source: 'path parameter',
          name: 'owner',
          route: 'GET /notes/:owner',
        );
        final input = ((rawInput) => decodeRpcInputWithLuthor<NoteOwnerDto>(
          rawInput: rawInput,
          method: 'note.read',
          validate: $NoteOwnerDtoValidate,
        ))(rawInput);
        return input;
      },
      handler: (context, request, pathParameters, input) {
        final output = container.noteController.read(input);
        return output;
      },
      metadata: metadataRegistry['note.read']!,
      guards: [container.noteOwnerGuard],
    ),
    RestUnaryRoute.withInput<NoteOwnerDto>(
      method: 'POST',
      path: '/notes',
      decodeInput: (request, pathParameters) {
        final rawInput = decodeRestRpcInputBody(
          request,
          route: 'POST /notes',
          parameterName: 'input',
        );
        final input = ((rawInput) => decodeRpcInputWithLuthor<NoteOwnerDto>(
          rawInput: rawInput,
          method: 'note.replace',
          validate: $NoteOwnerDtoValidate,
        ))(rawInput);
        return input;
      },
      handler: (context, request, pathParameters, input) {
        final output = container.noteController.replace(input);
        return output;
      },
      metadata: metadataRegistry['note.replace']!,
      guards: [container.noteOwnerGuard],
    ),
    RestUnaryRoute.withInput<NoteOwnerDto>(
      method: 'POST',
      path: '/notes/owner',
      decodeInput: (request, pathParameters) {
        final rawInput = decodeRestRpcInputBody(
          request,
          route: 'POST /notes/owner',
          parameterName: 'input',
        );
        final input = ((rawInput) => decodeRpcInputWithLuthor<NoteOwnerDto>(
          rawInput: rawInput,
          method: 'note.owner',
          validate: $NoteOwnerDtoValidate,
        ))(rawInput);
        return input;
      },
      handler: (context, request, pathParameters, input) {
        final output = container.noteController.owner(input);
        return output == null
            ? null
            : encodeRpcOutputJsonWithLuthor<NoteOwnerDto>(
                output: output,
                method: 'note.owner',
                toJson: (output) => output.toJson(),
                validateJson: $NoteOwnerDtoSchema.validate,
              );
      },
      metadata: metadataRegistry['note.owner']!,
      guards: [container.noteOwnerGuard],
    ),
    RestStreamRoute.withInput<NoteOwnerDto>(
      method: 'GET',
      path: '/notes/:owner/events',
      decodeInput: (request, pathParameters) {
        final rawInput = <String, Object?>{};
        rawInput['owner'] = decodeRestValue(
          rawValue: pathParameters['owner'],
          codec: RestValueCodec.string,
          source: 'path parameter',
          name: 'owner',
          route: 'GET /notes/:owner/events',
        );
        final input = ((rawInput) => decodeRpcInputWithLuthor<NoteOwnerDto>(
          rawInput: rawInput,
          method: 'note.watch',
          validate: $NoteOwnerDtoValidate,
        ))(rawInput);
        return input;
      },
      handler: (context, request, pathParameters, input) {
        final output = container.noteController.watch(input);
        return output.map((output) => output);
      },
      metadata: metadataRegistry['note.watch']!,
      guards: [container.noteOwnerGuard],
    ),
  ]);
}

/// Builds the providers and returns the REST routes; nothing disposes
/// the providers. Use `buildRpcApp`, whose `close` does, to manage them.
Future<RestRouteRegistry> _$createNoteModuleRestRouteRegistry({
  NoteModuleOverrides overrides = const NoteModuleOverrides(),
}) async => _$createNoteModuleRestRouteRegistryFromContainer(
  await _$createNoteModuleContainer(overrides: overrides),
);

Future<RestRouteRegistry> dartOrpcCreateNoteModuleRestRouteRegistry({
  NoteModuleOverrides overrides = const NoteModuleOverrides(),
}) => _$createNoteModuleRestRouteRegistry(overrides: overrides);

final ProcedureMetadataRegistry _$noteModuleProcedureMetadata =
    ProcedureMetadataRegistry([
      const ProcedureMetadata(
        rpcMethod: 'note.read',
        controllerNamespace: 'note',
        methodName: 'read',
        path: RestProcedureMetadata(method: 'GET', path: '/notes/:owner'),
        inputTypeCode: 'NoteOwnerDto',
        outputTypeCode: 'String',
        guardTypes: ['NoteOwnerGuard'],
        parameters: [
          ProcedureParameterMetadata(
            parameterName: 'owner',
            wireName: 'owner',
            source: ProcedureParameterSourceKind.path,
            typeCode: 'String',
          ),
        ],
      ),
      const ProcedureMetadata(
        rpcMethod: 'note.replace',
        controllerNamespace: 'note',
        methodName: 'replace',
        path: RestProcedureMetadata(method: 'POST', path: '/notes'),
        inputTypeCode: 'NoteOwnerDto',
        outputTypeCode: 'String',
        guardTypes: ['NoteOwnerGuard'],
        parameters: [
          ProcedureParameterMetadata(
            parameterName: 'input',
            wireName: 'input',
            source: ProcedureParameterSourceKind.body,
            typeCode: 'NoteOwnerDto',
          ),
        ],
      ),
      const ProcedureMetadata(
        rpcMethod: 'note.owner',
        controllerNamespace: 'note',
        methodName: 'owner',
        path: RestProcedureMetadata(method: 'POST', path: '/notes/owner'),
        inputTypeCode: 'NoteOwnerDto',
        outputTypeCode: 'NoteOwnerDto?',
        guardTypes: ['NoteOwnerGuard'],
        parameters: [
          ProcedureParameterMetadata(
            parameterName: 'input',
            wireName: 'input',
            source: ProcedureParameterSourceKind.body,
            typeCode: 'NoteOwnerDto',
          ),
        ],
      ),
      const ProcedureMetadata(
        rpcMethod: 'note.watch',
        controllerNamespace: 'note',
        methodName: 'watch',
        kind: RpcProcedureKind.serverStream,
        path: RestProcedureMetadata(
          method: 'GET',
          path: '/notes/:owner/events',
          responseKind: RestResponseKind.sse,
        ),
        inputTypeCode: 'NoteOwnerDto',
        outputTypeCode: 'String',
        guardTypes: ['NoteOwnerGuard'],
        parameters: [
          ProcedureParameterMetadata(
            parameterName: 'owner',
            wireName: 'owner',
            source: ProcedureParameterSourceKind.path,
            typeCode: 'String',
          ),
        ],
      ),
    ]);

ProcedureMetadataRegistry _$createNoteModuleProcedureMetadataRegistry() =>
    _$noteModuleProcedureMetadata;

ProcedureMetadataRegistry dartOrpcCreateNoteModuleProcedureMetadataRegistry() =>
    _$createNoteModuleProcedureMetadataRegistry();

JsonObject _$createNoteModuleOpenApiDocument({
  OpenApiDocumentOptions? options,
}) {
  final effectiveOptions = options ?? const OpenApiDocumentOptions();
  return createOpenApiDocument(
    title: effectiveOptions.title ?? 'Note API',
    version: effectiveOptions.version,
    description: effectiveOptions.description,
    servers: effectiveOptions.servers,
    procedures: _$createNoteModuleProcedureMetadataRegistry(),
    schemas: _$createNoteModuleDtoSchemaRegistry(),
    strictSchemas: effectiveOptions.strictSchemas,
  );
}

JsonObject dartOrpcCreateNoteModuleOpenApiDocument({
  OpenApiDocumentOptions? options,
}) => _$createNoteModuleOpenApiDocument(options: options);

Future<RpcHttpApp> _$buildNoteModuleRpcApp({
  NoteModuleOverrides overrides = const NoteModuleOverrides(),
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
  final effectiveOpenApiTitle = effectiveOpenApi.title ?? 'Note API';
  final effectiveOpenApiPath = effectiveDocs.openApiPath;
  final container = await _$createNoteModuleContainer(overrides: overrides);
  final procedures = _$createNoteModuleProcedureRegistryFromContainer(
    container,
  );
  final restRoutes = _$createNoteModuleRestRouteRegistryFromContainer(
    container,
  );
  return RpcHttpApp(
    procedures: procedures,
    restRoutes: restRoutes,
    onClose: container.dispose,
    openApiDocument: _$createNoteModuleOpenApiDocument(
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
      procedures: _$createNoteModuleProcedureMetadataRegistry(),
      dtoSchemas: _$createNoteModuleDtoSchemaRegistry(),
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

Future<RpcHttpApp> dartOrpcBuildNoteModuleRpcApp({
  NoteModuleOverrides overrides = const NoteModuleOverrides(),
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
}) => _$buildNoteModuleRpcApp(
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

DtoSchemaRegistry _$createNoteModuleLocalDtoSchemaRegistry() {
  return DtoSchemaRegistry(const [
    DtoSchemaMetadata(
      name: 'NoteOwnerDto',
      fields: [DtoFieldMetadata(wireName: 'owner', type: DtoStringType())],
    ),
  ]);
}

DtoSchemaRegistry dartOrpcCreateNoteModuleLocalDtoSchemaRegistry() =>
    _$createNoteModuleLocalDtoSchemaRegistry();

DtoSchemaRegistry _$createNoteModuleDtoSchemaRegistry() {
  return DtoSchemaRegistry([
    ..._$createNoteModuleLocalDtoSchemaRegistry().schemas,
  ]);
}

DtoSchemaRegistry dartOrpcCreateNoteModuleDtoSchemaRegistry() =>
    _$createNoteModuleDtoSchemaRegistry();

class NoteClientRoot {
  NoteClientRoot({required RpcClientTransports transports})
    : _transports = transports;

  final RpcClientTransports _transports;

  late final note = NoteClient(_transports);
}

class NoteClient {
  NoteClient(this._transports);

  final RpcClientTransports _transports;

  Future<String> read(NoteOwnerDto input) {
    return RpcCaller(_transports.requireUnary('note.read')).call<String>(
      method: 'note.read',
      input: input.toJson(),
      options: null,
      decode: (json) => json as String,
    );
  }

  Future<String> replace(NoteOwnerDto input) {
    return RpcCaller(_transports.requireUnary('note.replace')).call<String>(
      method: 'note.replace',
      input: input.toJson(),
      options: null,
      decode: (json) => json as String,
    );
  }

  Future<NoteOwnerDto?> owner(NoteOwnerDto input) {
    return RpcCaller(_transports.requireUnary('note.owner'))
        .call<NoteOwnerDto?>(
          method: 'note.owner',
          input: input.toJson(),
          options: null,
          decode: (json) => json == null
              ? null
              : NoteOwnerDto.fromJson(
                  Map<String, dynamic>.from(
                    expectJsonObject(
                      json,
                      context: 'RPC response for "note.owner"',
                    ),
                  ),
                ),
        );
  }

  Stream<String> watch(NoteOwnerDto input) {
    return RpcStreamCaller(_transports.requireStreaming('note.watch'))
        .call<String>(
          method: 'note.watch',
          input: input.toJson(),
          options: null,
          decode: (json) => json as String,
        );
  }
}

extension DartOrpcNoteModuleGenerated on NoteModule {
  Future<RpcProcedureRegistry> procedureRegistry({
    NoteModuleOverrides overrides = const NoteModuleOverrides(),
  }) => dartOrpcCreateNoteModuleProcedureRegistry(overrides: overrides);
  Future<RestRouteRegistry> restRouteRegistry({
    NoteModuleOverrides overrides = const NoteModuleOverrides(),
  }) => dartOrpcCreateNoteModuleRestRouteRegistry(overrides: overrides);
  ProcedureMetadataRegistry procedureMetadata() =>
      dartOrpcCreateNoteModuleProcedureMetadataRegistry();
  DtoSchemaRegistry dtoSchemaRegistry() =>
      dartOrpcCreateNoteModuleDtoSchemaRegistry();
  JsonObject openApiDocument({OpenApiDocumentOptions? options}) =>
      dartOrpcCreateNoteModuleOpenApiDocument(options: options);
  Future<RpcHttpApp> buildRpcApp({
    NoteModuleOverrides overrides = const NoteModuleOverrides(),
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
  }) => dartOrpcBuildNoteModuleRpcApp(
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
  NoteClientRoot createClient({required RpcClientTransports transports}) =>
      NoteClientRoot(transports: transports);
}
