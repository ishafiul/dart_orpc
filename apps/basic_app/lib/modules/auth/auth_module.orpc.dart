// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// **************************************************************************
// RpcModuleGenerator
// **************************************************************************

// ignore_for_file: unnecessary_import

export 'package:basic_app/modules/auth/auth_dtos.dart';
export 'package:basic_app/modules/auth/auth_module.dart';

import 'package:basic_app/database/app_database.dart';
import 'package:basic_app/modules/auth/auth_controller.dart';
import 'package:basic_app/modules/auth/auth_dtos.dart';
import 'package:basic_app/modules/auth/auth_module.dart';
import 'package:basic_app/modules/auth/auth_service.dart';
import 'package:dart_orpc/dart_orpc.dart' show RateLimitGuard;
import 'package:dart_orpc/dart_orpc.dart';

/// Replacements for the providers of an app built from
/// [AuthModule], for tests.
///
/// Each field that is set replaces that provider for everything
/// that depends on it. The app does not build, initialize or
/// dispose a replacement: whoever passes it owns it.
final class AuthModuleOverrides {
  const AuthModuleOverrides({this.authService, this.rateLimitGuard});

  final AuthService? authService;
  final RateLimitGuard? rateLimitGuard;
}

class _$AuthModuleContainer {
  _$AuthModuleContainer(
    this._scope, {
    required this.authService,
    required this.rateLimitGuard,
    required this.appDatabase,
    required this.authController,
  });

  final RpcProviderScope _scope;

  final AuthService authService;

  final RateLimitGuard rateLimitGuard;

  final AppDatabase appDatabase;

  final AuthController authController;

  /// Disposes what the container built, in reverse build order.
  Future<void> dispose() => _scope.dispose();
}

Future<_$AuthModuleContainer> _$createAuthModuleContainer({
  required AppDatabase appDatabase,
  AuthModuleOverrides overrides = const AuthModuleOverrides(),
}) => RpcProviderScope.build((scope) async {
  final authService =
      overrides.authService ?? await scope.own(AuthService(appDatabase));
  final rateLimitGuard =
      overrides.rateLimitGuard ?? await scope.own(RateLimitGuard());
  final authController = await scope.own(AuthController(authService));
  return _$AuthModuleContainer(
    scope,
    authService: authService,
    rateLimitGuard: rateLimitGuard,
    appDatabase: appDatabase,
    authController: authController,
  );
});

RpcProcedureRegistry _$createAuthModuleProcedureRegistryFromContainer(
  _$AuthModuleContainer container,
) {
  final metadataRegistry = _$authModuleProcedureMetadata;
  return RpcProcedureRegistry([
    RpcUnaryProcedure<SignUpDto, AuthResponseDto>(
      method: 'auth.signUp',
      decodeInput: (rawInput) => decodeRpcInputWithLuthor<SignUpDto>(
        rawInput: rawInput,
        method: 'auth.signUp',
        validate: $SignUpDtoValidate,
      ),
      encodeOutput: (output) => encodeRpcOutputJsonWithLuthor<AuthResponseDto>(
        output: output,
        method: 'auth.signUp',
        toJson: (output) => output.toJson(),
        validateJson: $AuthResponseDtoSchema.validate,
      ),
      metadata: metadataRegistry['auth.signUp']!,

      handler: (context, input) =>
          container.authController.signUp(context, input),
    ),
    RpcUnaryProcedure<LoginDto, AuthResponseDto>(
      method: 'auth.login',
      decodeInput: (rawInput) => decodeRpcInputWithLuthor<LoginDto>(
        rawInput: rawInput,
        method: 'auth.login',
        validate: $LoginDtoValidate,
      ),
      encodeOutput: (output) => encodeRpcOutputJsonWithLuthor<AuthResponseDto>(
        output: output,
        method: 'auth.login',
        toJson: (output) => output.toJson(),
        validateJson: $AuthResponseDtoSchema.validate,
      ),
      metadata: metadataRegistry['auth.login']!,
      guards: [container.rateLimitGuard],

      handler: (context, input) =>
          container.authController.login(context, input),
    ),
  ]);
}

/// Builds the providers and returns the procedures; nothing disposes
/// the providers. Use `buildRpcApp`, whose `close` does, to manage them.
Future<RpcProcedureRegistry> _$createAuthModuleProcedureRegistry({
  required AppDatabase appDatabase,
  AuthModuleOverrides overrides = const AuthModuleOverrides(),
}) async => _$createAuthModuleProcedureRegistryFromContainer(
  await _$createAuthModuleContainer(
    appDatabase: appDatabase,
    overrides: overrides,
  ),
);

Future<RpcProcedureRegistry> dartOrpcCreateAuthModuleProcedureRegistry({
  required AppDatabase appDatabase,
  AuthModuleOverrides overrides = const AuthModuleOverrides(),
}) => _$createAuthModuleProcedureRegistry(
  appDatabase: appDatabase,
  overrides: overrides,
);

Future<
  ({
    RpcProcedureRegistry procedures,
    RestRouteRegistry restRoutes,
    Future<void> Function() dispose,
  })
>
_$createAuthModuleRuntime({
  required AppDatabase appDatabase,
  AuthModuleOverrides overrides = const AuthModuleOverrides(),
}) async {
  final container = await _$createAuthModuleContainer(
    appDatabase: appDatabase,
    overrides: overrides,
  );
  return (
    procedures: _$createAuthModuleProcedureRegistryFromContainer(container),
    restRoutes: _$createAuthModuleRestRouteRegistryFromContainer(container),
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
dartOrpcCreateAuthModuleRuntime({
  required AppDatabase appDatabase,
  AuthModuleOverrides overrides = const AuthModuleOverrides(),
}) => _$createAuthModuleRuntime(appDatabase: appDatabase, overrides: overrides);

RestRouteRegistry _$createAuthModuleRestRouteRegistryFromContainer(
  _$AuthModuleContainer container,
) {
  final metadataRegistry = _$authModuleProcedureMetadata;
  return RestRouteRegistry([
    RestUnaryRoute.withInput<SignUpDto>(
      method: 'POST',
      path: '/auth/signup',
      decodeInput: (request, pathParameters) {
        final rawInput = decodeRestRpcInputBody(
          request,
          route: 'POST /auth/signup',
          parameterName: 'input',
        );
        final input = ((rawInput) => decodeRpcInputWithLuthor<SignUpDto>(
          rawInput: rawInput,
          method: 'auth.signUp',
          validate: $SignUpDtoValidate,
        ))(rawInput);
        return input;
      },
      handler: (context, request, pathParameters, input) async {
        final output = await container.authController.signUp(context, input);
        return encodeRpcOutputJsonWithLuthor<AuthResponseDto>(
          output: output,
          method: 'auth.signUp',
          toJson: (output) => output.toJson(),
          validateJson: $AuthResponseDtoSchema.validate,
        );
      },
      metadata: metadataRegistry['auth.signUp']!,
    ),
    RestUnaryRoute.withInput<LoginDto>(
      method: 'POST',
      path: '/auth/login',
      decodeInput: (request, pathParameters) {
        final rawInput = decodeRestRpcInputBody(
          request,
          route: 'POST /auth/login',
          parameterName: 'input',
        );
        final input = ((rawInput) => decodeRpcInputWithLuthor<LoginDto>(
          rawInput: rawInput,
          method: 'auth.login',
          validate: $LoginDtoValidate,
        ))(rawInput);
        return input;
      },
      handler: (context, request, pathParameters, input) async {
        final output = await container.authController.login(context, input);
        return encodeRpcOutputJsonWithLuthor<AuthResponseDto>(
          output: output,
          method: 'auth.login',
          toJson: (output) => output.toJson(),
          validateJson: $AuthResponseDtoSchema.validate,
        );
      },
      metadata: metadataRegistry['auth.login']!,
      guards: [container.rateLimitGuard],
    ),
  ]);
}

/// Builds the providers and returns the REST routes; nothing disposes
/// the providers. Use `buildRpcApp`, whose `close` does, to manage them.
Future<RestRouteRegistry> _$createAuthModuleRestRouteRegistry({
  required AppDatabase appDatabase,
  AuthModuleOverrides overrides = const AuthModuleOverrides(),
}) async => _$createAuthModuleRestRouteRegistryFromContainer(
  await _$createAuthModuleContainer(
    appDatabase: appDatabase,
    overrides: overrides,
  ),
);

Future<RestRouteRegistry> dartOrpcCreateAuthModuleRestRouteRegistry({
  required AppDatabase appDatabase,
  AuthModuleOverrides overrides = const AuthModuleOverrides(),
}) => _$createAuthModuleRestRouteRegistry(
  appDatabase: appDatabase,
  overrides: overrides,
);

final ProcedureMetadataRegistry _$authModuleProcedureMetadata =
    ProcedureMetadataRegistry([
      const ProcedureMetadata(
        rpcMethod: 'auth.signUp',
        controllerNamespace: 'auth',
        methodName: 'signUp',
        path: RestProcedureMetadata(method: 'POST', path: '/auth/signup'),
        inputTypeCode: 'SignUpDto',
        outputTypeCode: 'AuthResponseDto',
        description: 'Create an account and return a JWT access token.',
        tags: ['auth'],
        parameters: [
          ProcedureParameterMetadata(
            parameterName: 'input',
            wireName: 'input',
            source: ProcedureParameterSourceKind.body,
            typeCode: 'SignUpDto',
          ),
        ],
      ),
      const ProcedureMetadata(
        rpcMethod: 'auth.login',
        controllerNamespace: 'auth',
        methodName: 'login',
        path: RestProcedureMetadata(method: 'POST', path: '/auth/login'),
        inputTypeCode: 'LoginDto',
        outputTypeCode: 'AuthResponseDto',
        description: 'Authenticate with email and password.',
        tags: ['auth'],
        guardTypes: ['RateLimitGuard'],
        errors: [ProcedureErrorMetadata(RpcErrorCode.resourceExhausted)],
        customMetadata: [
          ProcedureCustomMetadata(
            key: 'rateLimit',
            value: {'maxCalls': 10, 'windowSeconds': 60},
          ),
        ],
        parameters: [
          ProcedureParameterMetadata(
            parameterName: 'input',
            wireName: 'input',
            source: ProcedureParameterSourceKind.body,
            typeCode: 'LoginDto',
          ),
        ],
      ),
    ]);

ProcedureMetadataRegistry _$createAuthModuleProcedureMetadataRegistry() =>
    _$authModuleProcedureMetadata;

ProcedureMetadataRegistry dartOrpcCreateAuthModuleProcedureMetadataRegistry() =>
    _$createAuthModuleProcedureMetadataRegistry();

JsonObject _$createAuthModuleOpenApiDocument({
  OpenApiDocumentOptions? options,
}) {
  final effectiveOptions = options ?? const OpenApiDocumentOptions();
  return createOpenApiDocument(
    title: effectiveOptions.title ?? 'Auth API',
    version: effectiveOptions.version,
    description: effectiveOptions.description,
    servers: effectiveOptions.servers,
    procedures: _$createAuthModuleProcedureMetadataRegistry(),
    schemas: _$createAuthModuleDtoSchemaRegistry(),
    strictSchemas: effectiveOptions.strictSchemas,
  );
}

JsonObject dartOrpcCreateAuthModuleOpenApiDocument({
  OpenApiDocumentOptions? options,
}) => _$createAuthModuleOpenApiDocument(options: options);

Future<RpcHttpApp> _$buildAuthModuleRpcApp({
  required AppDatabase appDatabase,
  AuthModuleOverrides overrides = const AuthModuleOverrides(),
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
  final effectiveOpenApiTitle = effectiveOpenApi.title ?? 'Auth API';
  final effectiveOpenApiPath = effectiveDocs.openApiPath;
  final container = await _$createAuthModuleContainer(
    appDatabase: appDatabase,
    overrides: overrides,
  );
  final procedures = _$createAuthModuleProcedureRegistryFromContainer(
    container,
  );
  final restRoutes = _$createAuthModuleRestRouteRegistryFromContainer(
    container,
  );
  return RpcHttpApp(
    procedures: procedures,
    restRoutes: restRoutes,
    onClose: container.dispose,
    openApiDocument: _$createAuthModuleOpenApiDocument(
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
      procedures: _$createAuthModuleProcedureMetadataRegistry(),
      dtoSchemas: _$createAuthModuleDtoSchemaRegistry(),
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

Future<RpcHttpApp> dartOrpcBuildAuthModuleRpcApp({
  required AppDatabase appDatabase,
  AuthModuleOverrides overrides = const AuthModuleOverrides(),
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
}) => _$buildAuthModuleRpcApp(
  appDatabase: appDatabase,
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

DtoSchemaRegistry _$createAuthModuleLocalDtoSchemaRegistry() {
  return DtoSchemaRegistry(const [
    DtoSchemaMetadata(
      name: 'AuthResponseDto',
      fields: [
        DtoFieldMetadata(wireName: 'accessToken', type: DtoStringType()),
        DtoFieldMetadata(wireName: 'expiresIn', type: DtoIntegerType()),
        DtoFieldMetadata(wireName: 'user', type: DtoObjectType('AuthUserDto')),
        DtoFieldMetadata(
          wireName: 'tokenType',
          type: DtoStringType(),
          required: false,
          defaultValue: 'Bearer',
        ),
      ],
    ),
    DtoSchemaMetadata(
      name: 'AuthUserDto',
      fields: [
        DtoFieldMetadata(wireName: 'id', type: DtoStringType()),
        DtoFieldMetadata(wireName: 'name', type: DtoStringType()),
        DtoFieldMetadata(wireName: 'email', type: DtoStringType()),
      ],
    ),
    DtoSchemaMetadata(
      name: 'LoginDto',
      fields: [
        DtoFieldMetadata(
          wireName: 'email',
          type: DtoStringType(),
          constraints: DtoFieldConstraints(
            max: 254,
            format: DtoStringFormat.email,
          ),
        ),
        DtoFieldMetadata(
          wireName: 'password',
          type: DtoStringType(),
          constraints: DtoFieldConstraints(
            min: 8,
            max: 72,
            pattern: '^(?=.*[A-Za-z])(?=.*\\d).+\$',
          ),
        ),
      ],
      unknownKeys: DtoUnknownKeys.strict,
    ),
    DtoSchemaMetadata(
      name: 'SignUpDto',
      fields: [
        DtoFieldMetadata(
          wireName: 'name',
          type: DtoStringType(),
          constraints: DtoFieldConstraints(min: 3),
        ),
        DtoFieldMetadata(
          wireName: 'email',
          type: DtoStringType(),
          constraints: DtoFieldConstraints(
            max: 254,
            format: DtoStringFormat.email,
          ),
        ),
        DtoFieldMetadata(
          wireName: 'password',
          type: DtoStringType(),
          constraints: DtoFieldConstraints(
            min: 8,
            max: 72,
            pattern: '^(?=.*[A-Za-z])(?=.*\\d).+\$',
          ),
        ),
      ],
      unknownKeys: DtoUnknownKeys.strict,
    ),
  ]);
}

DtoSchemaRegistry dartOrpcCreateAuthModuleLocalDtoSchemaRegistry() =>
    _$createAuthModuleLocalDtoSchemaRegistry();

DtoSchemaRegistry _$createAuthModuleDtoSchemaRegistry() {
  return DtoSchemaRegistry([
    ..._$createAuthModuleLocalDtoSchemaRegistry().schemas,
  ]);
}

DtoSchemaRegistry dartOrpcCreateAuthModuleDtoSchemaRegistry() =>
    _$createAuthModuleDtoSchemaRegistry();

class AuthClientRoot {
  AuthClientRoot({required RpcClientTransports transports})
    : _transports = transports;

  final RpcClientTransports _transports;

  late final auth = AuthClient(_transports);
}

class AuthClient {
  AuthClient(this._transports);

  final RpcClientTransports _transports;

  Future<AuthResponseDto> signUp(SignUpDto input) {
    return RpcCaller(_transports.requireUnary('auth.signUp'))
        .call<AuthResponseDto>(
          method: 'auth.signUp',
          input: input.toJson(),
          options: null,
          decode: (json) => AuthResponseDto.fromJson(
            Map<String, dynamic>.from(
              expectJsonObject(json, context: 'RPC response for "auth.signUp"'),
            ),
          ),
        );
  }

  Future<AuthResponseDto> login(LoginDto input) {
    return RpcCaller(_transports.requireUnary('auth.login'))
        .call<AuthResponseDto>(
          method: 'auth.login',
          input: input.toJson(),
          options: null,
          decode: (json) => AuthResponseDto.fromJson(
            Map<String, dynamic>.from(
              expectJsonObject(json, context: 'RPC response for "auth.login"'),
            ),
          ),
        );
  }
}

extension DartOrpcAuthModuleGenerated on AuthModule {
  Future<RpcProcedureRegistry> procedureRegistry({
    required AppDatabase appDatabase,
    AuthModuleOverrides overrides = const AuthModuleOverrides(),
  }) => dartOrpcCreateAuthModuleProcedureRegistry(
    appDatabase: appDatabase,
    overrides: overrides,
  );
  Future<RestRouteRegistry> restRouteRegistry({
    required AppDatabase appDatabase,
    AuthModuleOverrides overrides = const AuthModuleOverrides(),
  }) => dartOrpcCreateAuthModuleRestRouteRegistry(
    appDatabase: appDatabase,
    overrides: overrides,
  );
  ProcedureMetadataRegistry procedureMetadata() =>
      dartOrpcCreateAuthModuleProcedureMetadataRegistry();
  DtoSchemaRegistry dtoSchemaRegistry() =>
      dartOrpcCreateAuthModuleDtoSchemaRegistry();
  JsonObject openApiDocument({OpenApiDocumentOptions? options}) =>
      dartOrpcCreateAuthModuleOpenApiDocument(options: options);
  Future<RpcHttpApp> buildRpcApp({
    required AppDatabase appDatabase,
    AuthModuleOverrides overrides = const AuthModuleOverrides(),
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
  }) => dartOrpcBuildAuthModuleRpcApp(
    appDatabase: appDatabase,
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
  AuthClientRoot createClient({required RpcClientTransports transports}) =>
      AuthClientRoot(transports: transports);
}
