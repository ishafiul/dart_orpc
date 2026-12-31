// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// **************************************************************************
// RpcModuleGenerator
// **************************************************************************

// ignore_for_file: unnecessary_import

export 'package:basic_app/app.dart';
export 'package:basic_app/modules/auth/auth_module.orpc.dart';
export 'package:basic_app/modules/todo/todo_module.orpc.dart';
export 'package:basic_app/modules/todo_analysis/todo_analysis_module.orpc.dart';

import 'package:basic_app/app.dart';
import 'package:basic_app/database/app_database.dart';
import 'package:basic_app/database/database_module.orpc.dart';
import 'package:basic_app/guard/jwt_auth_guard.dart';
import 'package:basic_app/guard/logger_guard.dart';
import 'package:basic_app/guard/permission_guard.dart';
import 'package:basic_app/modules/auth/auth_controller.dart';
import 'package:basic_app/modules/auth/auth_module.orpc.dart';
import 'package:basic_app/modules/auth/auth_service.dart';
import 'package:basic_app/modules/todo/todo_controller.dart';
import 'package:basic_app/modules/todo/todo_dtos.dart';
import 'package:basic_app/modules/todo/todo_module.orpc.dart';
import 'package:basic_app/modules/todo/todo_service.dart';
import 'package:basic_app/modules/todo_analysis/todo_analysis_controller.dart';
import 'package:basic_app/modules/todo_analysis/todo_analysis_module.orpc.dart';
import 'package:basic_app/modules/todo_analysis/todo_analysis_service.dart';
import 'package:dart_orpc/dart_orpc.dart' show RateLimitGuard;
import 'package:dart_orpc/dart_orpc.dart';

/// Replacements for the providers of an app built from
/// [AppModule], for tests.
///
/// Each field that is set replaces that provider for everything
/// that depends on it. The app does not build, initialize or
/// dispose a replacement: whoever passes it owns it.
final class AppModuleOverrides {
  const AppModuleOverrides({
    this.appDatabase,
    this.authService,
    this.rateLimitGuard,
    this.todoService,
    this.basicAppJwtAuthGuard,
    this.todoRouteLoggerGuard,
    this.todoPermissionGuard,
    this.todoAnalysisService,
  });

  final AppDatabase? appDatabase;
  final AuthService? authService;
  final RateLimitGuard? rateLimitGuard;
  final TodoService? todoService;
  final BasicAppJwtAuthGuard? basicAppJwtAuthGuard;
  final TodoRouteLoggerGuard? todoRouteLoggerGuard;
  final TodoPermissionGuard? todoPermissionGuard;
  final TodoAnalysisService? todoAnalysisService;
}

class _$AppModuleContainer {
  _$AppModuleContainer(
    this._scope, {
    required this.appDatabase,
    required this.authService,
    required this.rateLimitGuard,
    required this.todoService,
    required this.basicAppJwtAuthGuard,
    required this.todoRouteLoggerGuard,
    required this.todoPermissionGuard,
    required this.todoAnalysisService,
    required this.authController,
    required this.todoController,
    required this.todoAnalysisController,
  });

  final RpcProviderScope _scope;

  final AppDatabase appDatabase;

  final AuthService authService;

  final RateLimitGuard rateLimitGuard;

  final TodoService todoService;

  final BasicAppJwtAuthGuard basicAppJwtAuthGuard;

  final TodoRouteLoggerGuard todoRouteLoggerGuard;

  final TodoPermissionGuard todoPermissionGuard;

  final TodoAnalysisService todoAnalysisService;

  final AuthController authController;

  final TodoController todoController;

  final TodoAnalysisController todoAnalysisController;

  /// Disposes what the container built, in reverse build order.
  Future<void> dispose() => _scope.dispose();
}

Future<_$AppModuleContainer> _$createAppModuleContainer({
  AppModuleOverrides overrides = const AppModuleOverrides(),
}) => RpcProviderScope.build((scope) async {
  final appDatabase =
      overrides.appDatabase ?? await scope.own(AppDatabase.atDefaultPath());
  final authService =
      overrides.authService ?? await scope.own(AuthService(appDatabase));
  final rateLimitGuard =
      overrides.rateLimitGuard ?? await scope.own(RateLimitGuard());
  final todoService =
      overrides.todoService ?? await scope.own(TodoService(appDatabase));
  final basicAppJwtAuthGuard =
      overrides.basicAppJwtAuthGuard ?? await scope.own(BasicAppJwtAuthGuard());
  final todoRouteLoggerGuard =
      overrides.todoRouteLoggerGuard ?? await scope.own(TodoRouteLoggerGuard());
  final todoPermissionGuard =
      overrides.todoPermissionGuard ?? await scope.own(TodoPermissionGuard());
  final todoAnalysisService =
      overrides.todoAnalysisService ??
      await scope.own(TodoAnalysisService(todoService));
  final authController = await scope.own(AuthController(authService));
  final todoController = await scope.own(TodoController(todoService));
  final todoAnalysisController = await scope.own(
    TodoAnalysisController(todoAnalysisService),
  );
  return _$AppModuleContainer(
    scope,
    appDatabase: appDatabase,
    authService: authService,
    rateLimitGuard: rateLimitGuard,
    todoService: todoService,
    basicAppJwtAuthGuard: basicAppJwtAuthGuard,
    todoRouteLoggerGuard: todoRouteLoggerGuard,
    todoPermissionGuard: todoPermissionGuard,
    todoAnalysisService: todoAnalysisService,
    authController: authController,
    todoController: todoController,
    todoAnalysisController: todoAnalysisController,
  );
});

RpcProcedureRegistry _$createAppModuleProcedureRegistryFromContainer(
  _$AppModuleContainer container,
) {
  final metadataRegistry = _$appModuleProcedureMetadata;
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
    RpcUnaryProcedure<Null, TodoListResponseDto>(
      method: 'todo.list',
      decodeInput: (rawInput) =>
          expectNoRpcInput(rawInput, context: 'RPC method "todo.list"'),
      encodeOutput: (output) =>
          encodeRpcOutputJsonWithLuthor<TodoListResponseDto>(
            output: output,
            method: 'todo.list',
            toJson: (output) => output.toJson(),
            validateJson: $TodoListResponseDtoSchema.validate,
          ),
      metadata: metadataRegistry['todo.list']!,
      guards: [
        container.basicAppJwtAuthGuard,
        container.todoRouteLoggerGuard,
        container.todoPermissionGuard,
      ],

      handler: (context, input) => container.todoController.list(context),
    ),
    RpcUnaryProcedure<TodoPageQueryDto, CursorPage<TodoResponseDto>>(
      method: 'todo.page',
      decodeInput: (rawInput) => decodeRpcInputWithLuthor<TodoPageQueryDto>(
        rawInput: rawInput,
        method: 'todo.page',
        validate: $TodoPageQueryDtoValidate,
      ),
      encodeOutput: (output) =>
          encodeRpcOutputJsonWithLuthor<CursorPage<TodoResponseDto>>(
            output: output,
            method: 'todo.page',
            toJson: (output) => output.toJson((item) => item.toJson()),
            validateJson: (json) => _$appModuleDtoValidators.validateJson(
              'CursorPageTodoResponseDto',
              json,
            ),
          ),
      metadata: metadataRegistry['todo.page']!,
      guards: [
        container.basicAppJwtAuthGuard,
        container.todoRouteLoggerGuard,
        container.todoPermissionGuard,
      ],

      handler: (context, input) =>
          container.todoController.page(context, input),
    ),
    RpcUnaryProcedure<Null, List<TodoResponseDto>>(
      method: 'todo.recent',
      decodeInput: (rawInput) =>
          expectNoRpcInput(rawInput, context: 'RPC method "todo.recent"'),
      encodeOutput: (output) => [
        for (final item in output)
          encodeRpcOutputJsonWithLuthor<TodoResponseDto>(
            output: item,
            method: 'todo.recent',
            toJson: (output) => output.toJson(),
            validateJson: $TodoResponseDtoSchema.validate,
          ),
      ],
      metadata: metadataRegistry['todo.recent']!,
      guards: [
        container.basicAppJwtAuthGuard,
        container.todoRouteLoggerGuard,
        container.todoPermissionGuard,
      ],

      handler: (context, input) => container.todoController.recent(context),
    ),
    RpcStreamProcedure<Null, TodoResponseDto>(
      method: 'todo.watch',
      decodeInput: (rawInput) =>
          expectNoRpcInput(rawInput, context: 'RPC method "todo.watch"'),
      encodeOutput: (output) => encodeRpcOutputJsonWithLuthor<TodoResponseDto>(
        output: output,
        method: 'todo.watch',
        toJson: (output) => output.toJson(),
        validateJson: $TodoResponseDtoSchema.validate,
      ),
      metadata: metadataRegistry['todo.watch']!,
      guards: [
        container.basicAppJwtAuthGuard,
        container.todoRouteLoggerGuard,
        container.todoPermissionGuard,
      ],

      handler: (context, input) => container.todoController.watch(context),
    ),
    RpcStreamProcedure<Null, TodoChangeResponseDto>(
      method: 'todo.watchLive',
      decodeInput: (rawInput) =>
          expectNoRpcInput(rawInput, context: 'RPC method "todo.watchLive"'),
      encodeOutput: (output) =>
          encodeRpcOutputJsonWithLuthor<TodoChangeResponseDto>(
            output: output,
            method: 'todo.watchLive',
            toJson: (output) => output.toJson(),
            validateJson: $TodoChangeResponseDtoSchema.validate,
          ),
      metadata: metadataRegistry['todo.watchLive']!,
      guards: [
        container.basicAppJwtAuthGuard,
        container.todoRouteLoggerGuard,
        container.todoPermissionGuard,
      ],

      handler: (context, input) => container.todoController.watchLive(context),
    ),
    RpcUnaryProcedure<GetTodoDto, TodoResponseDto>(
      method: 'todo.getById',
      decodeInput: (rawInput) => decodeRpcInputWithLuthor<GetTodoDto>(
        rawInput: rawInput,
        method: 'todo.getById',
        validate: $GetTodoDtoValidate,
      ),
      encodeOutput: (output) => encodeRpcOutputJsonWithLuthor<TodoResponseDto>(
        output: output,
        method: 'todo.getById',
        toJson: (output) => output.toJson(),
        validateJson: $TodoResponseDtoSchema.validate,
      ),
      metadata: metadataRegistry['todo.getById']!,
      guards: [
        container.basicAppJwtAuthGuard,
        container.todoRouteLoggerGuard,
        container.todoPermissionGuard,
      ],

      handler: (context, input) =>
          container.todoController.getById(context, input),
    ),
    RpcStreamProcedure<GetTodoDto, TodoResponseDto>(
      method: 'todo.watchById',
      decodeInput: (rawInput) => decodeRpcInputWithLuthor<GetTodoDto>(
        rawInput: rawInput,
        method: 'todo.watchById',
        validate: $GetTodoDtoValidate,
      ),
      encodeOutput: (output) => encodeRpcOutputJsonWithLuthor<TodoResponseDto>(
        output: output,
        method: 'todo.watchById',
        toJson: (output) => output.toJson(),
        validateJson: $TodoResponseDtoSchema.validate,
      ),
      metadata: metadataRegistry['todo.watchById']!,
      guards: [
        container.basicAppJwtAuthGuard,
        container.todoRouteLoggerGuard,
        container.todoPermissionGuard,
      ],

      handler: (context, input) =>
          container.todoController.watchById(context, input),
    ),
    RpcUnaryProcedure<CreateTodoDto, TodoResponseDto>(
      method: 'todo.create',
      decodeInput: (rawInput) => decodeRpcInputWithLuthor<CreateTodoDto>(
        rawInput: rawInput,
        method: 'todo.create',
        validate: $CreateTodoDtoValidate,
      ),
      encodeOutput: (output) => encodeRpcOutputJsonWithLuthor<TodoResponseDto>(
        output: output,
        method: 'todo.create',
        toJson: (output) => output.toJson(),
        validateJson: $TodoResponseDtoSchema.validate,
      ),
      metadata: metadataRegistry['todo.create']!,
      guards: [
        container.basicAppJwtAuthGuard,
        container.todoRouteLoggerGuard,
        container.todoPermissionGuard,
      ],

      handler: (context, input) =>
          container.todoController.create(context, input),
    ),
    RpcUnaryProcedure<UpdateTodoDto, TodoResponseDto>(
      method: 'todo.update',
      decodeInput: (rawInput) => decodeRpcInputWithLuthor<UpdateTodoDto>(
        rawInput: rawInput,
        method: 'todo.update',
        validate: $UpdateTodoDtoValidate,
      ),
      encodeOutput: (output) => encodeRpcOutputJsonWithLuthor<TodoResponseDto>(
        output: output,
        method: 'todo.update',
        toJson: (output) => output.toJson(),
        validateJson: $TodoResponseDtoSchema.validate,
      ),
      metadata: metadataRegistry['todo.update']!,
      guards: [
        container.basicAppJwtAuthGuard,
        container.todoRouteLoggerGuard,
        container.todoPermissionGuard,
      ],

      handler: (context, input) =>
          container.todoController.update(context, input),
    ),
    RpcClientStreamProcedure<CreateTodoDto, TodoListResponseDto>(
      method: 'todo.importMany',
      decodeInput: (rawInput) => decodeRpcInputWithLuthor<CreateTodoDto>(
        rawInput: rawInput,
        method: 'todo.importMany',
        validate: $CreateTodoDtoValidate,
      ),
      encodeOutput: (output) =>
          encodeRpcOutputJsonWithLuthor<TodoListResponseDto>(
            output: output,
            method: 'todo.importMany',
            toJson: (output) => output.toJson(),
            validateJson: $TodoListResponseDtoSchema.validate,
          ),
      metadata: metadataRegistry['todo.importMany']!,
      guards: [
        container.basicAppJwtAuthGuard,
        container.todoRouteLoggerGuard,
        container.todoPermissionGuard,
      ],

      handler: (context, input) =>
          container.todoController.importMany(context, input),
    ),
    RpcBidiStreamProcedure<SearchTodosDto, TodoListResponseDto>(
      method: 'todo.search',
      decodeInput: (rawInput) => decodeRpcInputWithLuthor<SearchTodosDto>(
        rawInput: rawInput,
        method: 'todo.search',
        validate: $SearchTodosDtoValidate,
      ),
      encodeOutput: (output) =>
          encodeRpcOutputJsonWithLuthor<TodoListResponseDto>(
            output: output,
            method: 'todo.search',
            toJson: (output) => output.toJson(),
            validateJson: $TodoListResponseDtoSchema.validate,
          ),
      metadata: metadataRegistry['todo.search']!,
      guards: [
        container.basicAppJwtAuthGuard,
        container.todoRouteLoggerGuard,
        container.todoPermissionGuard,
      ],

      handler: (context, input) =>
          container.todoController.search(context, input),
    ),
    RpcUnaryProcedure<AttachTodoFileDto, TodoAttachmentResponseDto>(
      method: 'todo.attach',
      decodeInput: (rawInput) => decodeRpcInputWithLuthor<AttachTodoFileDto>(
        rawInput: rawInput,
        method: 'todo.attach',
        validate: (json) => _$appModuleDtoValidators.validate(
          'AttachTodoFileDto',
          json,
          fromJson: (json) => AttachTodoFileDto.fromJson(
            expectJsonObject(json, context: 'todo.attach'),
          ),
        ),
      ),
      encodeOutput: (output) =>
          encodeRpcOutputJsonWithLuthor<TodoAttachmentResponseDto>(
            output: output,
            method: 'todo.attach',
            toJson: (output) => output.toJson(),
            validateJson: $TodoAttachmentResponseDtoSchema.validate,
          ),
      metadata: metadataRegistry['todo.attach']!,
      guards: [
        container.basicAppJwtAuthGuard,
        container.todoRouteLoggerGuard,
        container.todoPermissionGuard,
      ],

      handler: (context, input) =>
          container.todoController.attach(context, input),
    ),
    RpcUnaryProcedure<GetTodoDto, DeleteTodoResponseDto>(
      method: 'todo.delete',
      decodeInput: (rawInput) => decodeRpcInputWithLuthor<GetTodoDto>(
        rawInput: rawInput,
        method: 'todo.delete',
        validate: $GetTodoDtoValidate,
      ),
      encodeOutput: (output) =>
          encodeRpcOutputJsonWithLuthor<DeleteTodoResponseDto>(
            output: output,
            method: 'todo.delete',
            toJson: (output) => output.toJson(),
            validateJson: $DeleteTodoResponseDtoSchema.validate,
          ),
      metadata: metadataRegistry['todo.delete']!,
      guards: [
        container.basicAppJwtAuthGuard,
        container.todoRouteLoggerGuard,
        container.todoPermissionGuard,
      ],

      handler: (context, input) =>
          container.todoController.delete(context, input),
    ),
    RpcUnaryProcedure<Null, TodoAnalysisSummaryDto>(
      method: 'todoAnalysis.summary',
      decodeInput: (rawInput) => expectNoRpcInput(
        rawInput,
        context: 'RPC method "todoAnalysis.summary"',
      ),
      encodeOutput: (output) =>
          encodeRpcOutputJsonWithLuthor<TodoAnalysisSummaryDto>(
            output: output,
            method: 'todoAnalysis.summary',
            toJson: (output) => output.toJson(),
            validateJson: $TodoAnalysisSummaryDtoSchema.validate,
          ),
      metadata: metadataRegistry['todoAnalysis.summary']!,

      handler: (context, input) =>
          container.todoAnalysisController.summary(context),
    ),
  ]);
}

/// Builds the providers and returns the procedures; nothing disposes
/// the providers. Use `buildRpcApp`, whose `close` does, to manage them.
Future<RpcProcedureRegistry> _$createAppModuleProcedureRegistry({
  AppModuleOverrides overrides = const AppModuleOverrides(),
}) async => _$createAppModuleProcedureRegistryFromContainer(
  await _$createAppModuleContainer(overrides: overrides),
);

Future<RpcProcedureRegistry> dartOrpcCreateAppModuleProcedureRegistry({
  AppModuleOverrides overrides = const AppModuleOverrides(),
}) => _$createAppModuleProcedureRegistry(overrides: overrides);

Future<
  ({
    RpcProcedureRegistry procedures,
    RestRouteRegistry restRoutes,
    Future<void> Function() dispose,
  })
>
_$createAppModuleRuntime({
  AppModuleOverrides overrides = const AppModuleOverrides(),
}) async {
  final container = await _$createAppModuleContainer(overrides: overrides);
  return (
    procedures: _$createAppModuleProcedureRegistryFromContainer(container),
    restRoutes: _$createAppModuleRestRouteRegistryFromContainer(container),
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
dartOrpcCreateAppModuleRuntime({
  AppModuleOverrides overrides = const AppModuleOverrides(),
}) => _$createAppModuleRuntime(overrides: overrides);

RestRouteRegistry _$createAppModuleRestRouteRegistryFromContainer(
  _$AppModuleContainer container,
) {
  final metadataRegistry = _$appModuleProcedureMetadata;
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
    RestUnaryRoute(
      method: 'GET',
      path: '/todos',
      handler: (context, request, pathParameters) async {
        final output = await container.todoController.list(context);
        return encodeRpcOutputJsonWithLuthor<TodoListResponseDto>(
          output: output,
          method: 'todo.list',
          toJson: (output) => output.toJson(),
          validateJson: $TodoListResponseDtoSchema.validate,
        );
      },
      metadata: metadataRegistry['todo.list']!,
      guards: [
        container.basicAppJwtAuthGuard,
        container.todoRouteLoggerGuard,
        container.todoPermissionGuard,
      ],
    ),
    RestUnaryRoute.withInput<TodoPageQueryDto>(
      method: 'GET',
      path: '/todos/page',
      decodeInput: (request, pathParameters) {
        final rawInput = <String, Object?>{};
        rawInput['cursor'] = decodeOptionalRestValue(
          rawValue: lookupRestQueryParameter(
            request,
            'cursor',
            route: 'GET /todos/page',
          ),
          codec: RestValueCodec.string,
          source: 'query parameter',
          name: 'cursor',
          route: 'GET /todos/page',
        );
        rawInput['limit'] = decodeOptionalRestValue(
          rawValue: lookupRestQueryParameter(
            request,
            'limit',
            route: 'GET /todos/page',
          ),
          codec: RestValueCodec.integer,
          source: 'query parameter',
          name: 'limit',
          route: 'GET /todos/page',
        );
        final input = ((rawInput) => decodeRpcInputWithLuthor<TodoPageQueryDto>(
          rawInput: rawInput,
          method: 'todo.page',
          validate: $TodoPageQueryDtoValidate,
        ))(rawInput);
        return input;
      },
      handler: (context, request, pathParameters, input) async {
        final output = await container.todoController.page(context, input);
        return encodeRpcOutputJsonWithLuthor<CursorPage<TodoResponseDto>>(
          output: output,
          method: 'todo.page',
          toJson: (output) => output.toJson((item) => item.toJson()),
          validateJson: (json) => _$appModuleDtoValidators.validateJson(
            'CursorPageTodoResponseDto',
            json,
          ),
        );
      },
      metadata: metadataRegistry['todo.page']!,
      guards: [
        container.basicAppJwtAuthGuard,
        container.todoRouteLoggerGuard,
        container.todoPermissionGuard,
      ],
    ),
    RestUnaryRoute(
      method: 'GET',
      path: '/todos/recent',
      handler: (context, request, pathParameters) async {
        final output = await container.todoController.recent(context);
        return [
          for (final item in output)
            encodeRpcOutputJsonWithLuthor<TodoResponseDto>(
              output: item,
              method: 'todo.recent',
              toJson: (output) => output.toJson(),
              validateJson: $TodoResponseDtoSchema.validate,
            ),
        ];
      },
      metadata: metadataRegistry['todo.recent']!,
      guards: [
        container.basicAppJwtAuthGuard,
        container.todoRouteLoggerGuard,
        container.todoPermissionGuard,
      ],
    ),
    RestStreamRoute(
      method: 'GET',
      path: '/todos/events',
      handler: (context, request, pathParameters) {
        final output = container.todoController.watch(context);
        return output.map(
          (output) => encodeRpcOutputJsonWithLuthor<TodoResponseDto>(
            output: output,
            method: 'todo.watch',
            toJson: (output) => output.toJson(),
            validateJson: $TodoResponseDtoSchema.validate,
          ),
        );
      },
      metadata: metadataRegistry['todo.watch']!,
      guards: [
        container.basicAppJwtAuthGuard,
        container.todoRouteLoggerGuard,
        container.todoPermissionGuard,
      ],
    ),
    RestStreamRoute(
      method: 'GET',
      path: '/todos/live-events',
      handler: (context, request, pathParameters) {
        final output = container.todoController.watchLive(context);
        return output.map(
          (output) => encodeRpcOutputJsonWithLuthor<TodoChangeResponseDto>(
            output: output,
            method: 'todo.watchLive',
            toJson: (output) => output.toJson(),
            validateJson: $TodoChangeResponseDtoSchema.validate,
          ),
        );
      },
      metadata: metadataRegistry['todo.watchLive']!,
      guards: [
        container.basicAppJwtAuthGuard,
        container.todoRouteLoggerGuard,
        container.todoPermissionGuard,
      ],
    ),
    RestUnaryRoute.withInput<GetTodoDto>(
      method: 'GET',
      path: '/todos/:id',
      decodeInput: (request, pathParameters) {
        final rawInput = <String, Object?>{};
        rawInput['id'] = decodeRestValue(
          rawValue: pathParameters['id'],
          codec: RestValueCodec.integer,
          source: 'path parameter',
          name: 'id',
          route: 'GET /todos/:id',
        );
        final input = ((rawInput) => decodeRpcInputWithLuthor<GetTodoDto>(
          rawInput: rawInput,
          method: 'todo.getById',
          validate: $GetTodoDtoValidate,
        ))(rawInput);
        return input;
      },
      handler: (context, request, pathParameters, input) async {
        final output = await container.todoController.getById(context, input);
        return encodeRpcOutputJsonWithLuthor<TodoResponseDto>(
          output: output,
          method: 'todo.getById',
          toJson: (output) => output.toJson(),
          validateJson: $TodoResponseDtoSchema.validate,
        );
      },
      metadata: metadataRegistry['todo.getById']!,
      guards: [
        container.basicAppJwtAuthGuard,
        container.todoRouteLoggerGuard,
        container.todoPermissionGuard,
      ],
    ),
    RestStreamRoute.withInput<GetTodoDto>(
      method: 'GET',
      path: '/todos/:id/events',
      decodeInput: (request, pathParameters) {
        final rawInput = <String, Object?>{};
        rawInput['id'] = decodeRestValue(
          rawValue: pathParameters['id'],
          codec: RestValueCodec.integer,
          source: 'path parameter',
          name: 'id',
          route: 'GET /todos/:id/events',
        );
        final input = ((rawInput) => decodeRpcInputWithLuthor<GetTodoDto>(
          rawInput: rawInput,
          method: 'todo.watchById',
          validate: $GetTodoDtoValidate,
        ))(rawInput);
        return input;
      },
      handler: (context, request, pathParameters, input) {
        final output = container.todoController.watchById(context, input);
        return output.map(
          (output) => encodeRpcOutputJsonWithLuthor<TodoResponseDto>(
            output: output,
            method: 'todo.watchById',
            toJson: (output) => output.toJson(),
            validateJson: $TodoResponseDtoSchema.validate,
          ),
        );
      },
      metadata: metadataRegistry['todo.watchById']!,
      guards: [
        container.basicAppJwtAuthGuard,
        container.todoRouteLoggerGuard,
        container.todoPermissionGuard,
      ],
    ),
    RestUnaryRoute.withInput<CreateTodoDto>(
      method: 'POST',
      path: '/todos',
      decodeInput: (request, pathParameters) {
        final rawInput = decodeRestRpcInputBody(
          request,
          route: 'POST /todos',
          parameterName: 'input',
        );
        final input = ((rawInput) => decodeRpcInputWithLuthor<CreateTodoDto>(
          rawInput: rawInput,
          method: 'todo.create',
          validate: $CreateTodoDtoValidate,
        ))(rawInput);
        return input;
      },
      handler: (context, request, pathParameters, input) async {
        final output = await container.todoController.create(context, input);
        return encodeRpcOutputJsonWithLuthor<TodoResponseDto>(
          output: output,
          method: 'todo.create',
          toJson: (output) => output.toJson(),
          validateJson: $TodoResponseDtoSchema.validate,
        );
      },
      metadata: metadataRegistry['todo.create']!,
      guards: [
        container.basicAppJwtAuthGuard,
        container.todoRouteLoggerGuard,
        container.todoPermissionGuard,
      ],
    ),
    RestUnaryRoute.withInput<UpdateTodoDto>(
      method: 'PATCH',
      path: '/todos/:id',
      decodeInput: (request, pathParameters) {
        final rawInput = decodeRestRpcInputBody(
          request,
          route: 'PATCH /todos/:id',
          parameterName: 'input',
        );
        rawInput['id'] = decodeRestValue(
          rawValue: pathParameters['id'],
          codec: RestValueCodec.integer,
          source: 'path parameter',
          name: 'id',
          route: 'PATCH /todos/:id',
        );
        final input = ((rawInput) => decodeRpcInputWithLuthor<UpdateTodoDto>(
          rawInput: rawInput,
          method: 'todo.update',
          validate: $UpdateTodoDtoValidate,
        ))(rawInput);
        return input;
      },
      handler: (context, request, pathParameters, input) async {
        final output = await container.todoController.update(context, input);
        return encodeRpcOutputJsonWithLuthor<TodoResponseDto>(
          output: output,
          method: 'todo.update',
          toJson: (output) => output.toJson(),
          validateJson: $TodoResponseDtoSchema.validate,
        );
      },
      metadata: metadataRegistry['todo.update']!,
      guards: [
        container.basicAppJwtAuthGuard,
        container.todoRouteLoggerGuard,
        container.todoPermissionGuard,
      ],
    ),
    RestUnaryRoute.withInput<AttachTodoFileDto>(
      method: 'POST',
      path: '/todos/:id/attachments',
      decodeInput: (request, pathParameters) {
        final rawInput = decodeRestRpcInputBody(
          request,
          route: 'POST /todos/:id/attachments',
          parameterName: 'input',
        );
        rawInput['id'] = decodeRestValue(
          rawValue: pathParameters['id'],
          codec: RestValueCodec.integer,
          source: 'path parameter',
          name: 'id',
          route: 'POST /todos/:id/attachments',
        );
        final input = ((rawInput) =>
            decodeRpcInputWithLuthor<AttachTodoFileDto>(
              rawInput: rawInput,
              method: 'todo.attach',
              validate: (json) => _$appModuleDtoValidators.validate(
                'AttachTodoFileDto',
                json,
                fromJson: (json) => AttachTodoFileDto.fromJson(
                  expectJsonObject(json, context: 'todo.attach'),
                ),
              ),
            ))(rawInput);
        return input;
      },
      handler: (context, request, pathParameters, input) async {
        final output = await container.todoController.attach(context, input);
        return encodeRpcOutputJsonWithLuthor<TodoAttachmentResponseDto>(
          output: output,
          method: 'todo.attach',
          toJson: (output) => output.toJson(),
          validateJson: $TodoAttachmentResponseDtoSchema.validate,
        );
      },
      metadata: metadataRegistry['todo.attach']!,
      guards: [
        container.basicAppJwtAuthGuard,
        container.todoRouteLoggerGuard,
        container.todoPermissionGuard,
      ],
    ),
    RestUnaryRoute.withInput<GetTodoDto>(
      method: 'DELETE',
      path: '/todos/:id',
      decodeInput: (request, pathParameters) {
        final rawInput = <String, Object?>{};
        rawInput['id'] = decodeRestValue(
          rawValue: pathParameters['id'],
          codec: RestValueCodec.integer,
          source: 'path parameter',
          name: 'id',
          route: 'DELETE /todos/:id',
        );
        final input = ((rawInput) => decodeRpcInputWithLuthor<GetTodoDto>(
          rawInput: rawInput,
          method: 'todo.delete',
          validate: $GetTodoDtoValidate,
        ))(rawInput);
        return input;
      },
      handler: (context, request, pathParameters, input) async {
        final output = await container.todoController.delete(context, input);
        return encodeRpcOutputJsonWithLuthor<DeleteTodoResponseDto>(
          output: output,
          method: 'todo.delete',
          toJson: (output) => output.toJson(),
          validateJson: $DeleteTodoResponseDtoSchema.validate,
        );
      },
      metadata: metadataRegistry['todo.delete']!,
      guards: [
        container.basicAppJwtAuthGuard,
        container.todoRouteLoggerGuard,
        container.todoPermissionGuard,
      ],
    ),
    RestUnaryRoute(
      method: 'GET',
      path: '/todos/analysis/summary',
      handler: (context, request, pathParameters) async {
        final output = await container.todoAnalysisController.summary(context);
        return encodeRpcOutputJsonWithLuthor<TodoAnalysisSummaryDto>(
          output: output,
          method: 'todoAnalysis.summary',
          toJson: (output) => output.toJson(),
          validateJson: $TodoAnalysisSummaryDtoSchema.validate,
        );
      },
      metadata: metadataRegistry['todoAnalysis.summary']!,
    ),
  ]);
}

/// Builds the providers and returns the REST routes; nothing disposes
/// the providers. Use `buildRpcApp`, whose `close` does, to manage them.
Future<RestRouteRegistry> _$createAppModuleRestRouteRegistry({
  AppModuleOverrides overrides = const AppModuleOverrides(),
}) async => _$createAppModuleRestRouteRegistryFromContainer(
  await _$createAppModuleContainer(overrides: overrides),
);

Future<RestRouteRegistry> dartOrpcCreateAppModuleRestRouteRegistry({
  AppModuleOverrides overrides = const AppModuleOverrides(),
}) => _$createAppModuleRestRouteRegistry(overrides: overrides);

final ProcedureMetadataRegistry
_$appModuleProcedureMetadata = ProcedureMetadataRegistry([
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
  const ProcedureMetadata(
    rpcMethod: 'todo.list',
    controllerNamespace: 'todo',
    methodName: 'list',
    path: RestProcedureMetadata(method: 'GET', path: '/todos'),
    outputTypeCode: 'TodoListResponseDto',
    description: 'List all todos.',
    tags: ['todo'],
    guardTypes: [
      'BasicAppJwtAuthGuard',
      'TodoRouteLoggerGuard',
      'TodoPermissionGuard',
    ],
    securityRequirements: [ProcedureSecurityRequirement('bearerAuth')],
    customMetadata: [
      ProcedureCustomMetadata(
        key: 'permissions',
        value: {
          'allOf': ['todo.read'],
        },
      ),
    ],
  ),
  const ProcedureMetadata(
    rpcMethod: 'todo.page',
    controllerNamespace: 'todo',
    methodName: 'page',
    path: RestProcedureMetadata(method: 'GET', path: '/todos/page'),
    inputTypeCode: 'TodoPageQueryDto',
    outputTypeCode: 'CursorPage<TodoResponseDto>',
    description: 'List todos a page at a time, oldest first.',
    tags: ['todo'],
    guardTypes: [
      'BasicAppJwtAuthGuard',
      'TodoRouteLoggerGuard',
      'TodoPermissionGuard',
    ],
    securityRequirements: [ProcedureSecurityRequirement('bearerAuth')],
    customMetadata: [
      ProcedureCustomMetadata(
        key: 'permissions',
        value: {
          'allOf': ['todo.read'],
        },
      ),
    ],
    parameters: [
      ProcedureParameterMetadata(
        parameterName: 'cursor',
        wireName: 'cursor',
        source: ProcedureParameterSourceKind.query,
        typeCode: 'String?',
      ),
      ProcedureParameterMetadata(
        parameterName: 'limit',
        wireName: 'limit',
        source: ProcedureParameterSourceKind.query,
        typeCode: 'int',
        required: false,
        constraints: DtoFieldConstraints(min: 1, max: 100),
        defaultValue: 20,
      ),
    ],
  ),
  const ProcedureMetadata(
    rpcMethod: 'todo.recent',
    controllerNamespace: 'todo',
    methodName: 'recent',
    path: RestProcedureMetadata(method: 'GET', path: '/todos/recent'),
    outputTypeCode: 'List<TodoResponseDto>',
    description: 'List the last todos created, newest first.',
    tags: ['todo'],
    guardTypes: [
      'BasicAppJwtAuthGuard',
      'TodoRouteLoggerGuard',
      'TodoPermissionGuard',
    ],
    securityRequirements: [ProcedureSecurityRequirement('bearerAuth')],
    customMetadata: [
      ProcedureCustomMetadata(
        key: 'permissions',
        value: {
          'allOf': ['todo.read'],
        },
      ),
    ],
  ),
  const ProcedureMetadata(
    rpcMethod: 'todo.watch',
    controllerNamespace: 'todo',
    methodName: 'watch',
    kind: RpcProcedureKind.serverStream,
    path: RestProcedureMetadata(
      method: 'GET',
      path: '/todos/events',
      responseKind: RestResponseKind.sse,
    ),
    outputTypeCode: 'TodoResponseDto',
    description: 'Stream the current todo snapshot as validated events.',
    tags: ['todo'],
    guardTypes: [
      'BasicAppJwtAuthGuard',
      'TodoRouteLoggerGuard',
      'TodoPermissionGuard',
    ],
    securityRequirements: [ProcedureSecurityRequirement('bearerAuth')],
    customMetadata: [
      ProcedureCustomMetadata(
        key: 'permissions',
        value: {
          'allOf': ['todo.read'],
        },
      ),
    ],
  ),
  const ProcedureMetadata(
    rpcMethod: 'todo.watchLive',
    controllerNamespace: 'todo',
    methodName: 'watchLive',
    kind: RpcProcedureKind.serverStream,
    resumeCursorKey: 'sequence',
    path: RestProcedureMetadata(
      method: 'GET',
      path: '/todos/live-events',
      responseKind: RestResponseKind.sse,
    ),
    outputTypeCode: 'TodoChangeResponseDto',
    description: 'Stream todo create, update, and delete events as they happen. Reconnecting clients resume after the last sequence they saw.',
    tags: ['todo'],
    guardTypes: [
      'BasicAppJwtAuthGuard',
      'TodoRouteLoggerGuard',
      'TodoPermissionGuard',
    ],
    securityRequirements: [ProcedureSecurityRequirement('bearerAuth')],
    errors: [
      ProcedureErrorMetadata(RpcErrorCode.badRequest),
      ProcedureErrorMetadata(RpcErrorCode.conflict),
    ],
    customMetadata: [
      ProcedureCustomMetadata(
        key: 'permissions',
        value: {
          'allOf': ['todo.read'],
        },
      ),
    ],
  ),
  const ProcedureMetadata(
    rpcMethod: 'todo.getById',
    controllerNamespace: 'todo',
    methodName: 'getById',
    path: RestProcedureMetadata(method: 'GET', path: '/todos/:id'),
    inputTypeCode: 'GetTodoDto',
    outputTypeCode: 'TodoResponseDto',
    description: 'Get a single todo by id.',
    tags: ['todo'],
    guardTypes: [
      'BasicAppJwtAuthGuard',
      'TodoRouteLoggerGuard',
      'TodoPermissionGuard',
    ],
    securityRequirements: [ProcedureSecurityRequirement('bearerAuth')],
    errors: [ProcedureErrorMetadata(RpcErrorCode.notFound)],
    customMetadata: [
      ProcedureCustomMetadata(
        key: 'permissions',
        value: {
          'allOf': ['todo.read'],
        },
      ),
    ],
    parameters: [
      ProcedureParameterMetadata(
        parameterName: 'id',
        wireName: 'id',
        source: ProcedureParameterSourceKind.path,
        typeCode: 'int',
      ),
    ],
  ),
  const ProcedureMetadata(
    rpcMethod: 'todo.watchById',
    controllerNamespace: 'todo',
    methodName: 'watchById',
    kind: RpcProcedureKind.serverStream,
    path: RestProcedureMetadata(
      method: 'GET',
      path: '/todos/:id/events',
      responseKind: RestResponseKind.sse,
    ),
    inputTypeCode: 'GetTodoDto',
    outputTypeCode: 'TodoResponseDto',
    description: 'Stream the current state of a single todo.',
    tags: ['todo'],
    guardTypes: [
      'BasicAppJwtAuthGuard',
      'TodoRouteLoggerGuard',
      'TodoPermissionGuard',
    ],
    securityRequirements: [ProcedureSecurityRequirement('bearerAuth')],
    errors: [ProcedureErrorMetadata(RpcErrorCode.notFound)],
    customMetadata: [
      ProcedureCustomMetadata(
        key: 'permissions',
        value: {
          'allOf': ['todo.read'],
        },
      ),
    ],
    parameters: [
      ProcedureParameterMetadata(
        parameterName: 'id',
        wireName: 'id',
        source: ProcedureParameterSourceKind.path,
        typeCode: 'int',
      ),
    ],
  ),
  const ProcedureMetadata(
    rpcMethod: 'todo.create',
    controllerNamespace: 'todo',
    methodName: 'create',
    path: RestProcedureMetadata(method: 'POST', path: '/todos'),
    inputTypeCode: 'CreateTodoDto',
    outputTypeCode: 'TodoResponseDto',
    summary: 'Create a todo',
    description: 'Create a todo.',
    examples: [
      ProcedureExampleMetadata(
        'groceries',
        input: {'title': 'Buy milk'},
        output: {'id': 1, 'title': 'Buy milk', 'completed': false},
      ),
    ],
    tags: ['todo'],
    guardTypes: [
      'BasicAppJwtAuthGuard',
      'TodoRouteLoggerGuard',
      'TodoPermissionGuard',
    ],
    securityRequirements: [ProcedureSecurityRequirement('bearerAuth')],
    customMetadata: [
      ProcedureCustomMetadata(
        key: 'permissions',
        value: {
          'allOf': ['tenant.active'],
        },
      ),
    ],
    parameters: [
      ProcedureParameterMetadata(
        parameterName: 'input',
        wireName: 'input',
        source: ProcedureParameterSourceKind.body,
        typeCode: 'CreateTodoDto',
      ),
    ],
  ),
  const ProcedureMetadata(
    rpcMethod: 'todo.update',
    controllerNamespace: 'todo',
    methodName: 'update',
    path: RestProcedureMetadata(method: 'PATCH', path: '/todos/:id'),
    inputTypeCode: 'UpdateTodoDto',
    outputTypeCode: 'TodoResponseDto',
    description: 'Update a todo.',
    tags: ['todo'],
    guardTypes: [
      'BasicAppJwtAuthGuard',
      'TodoRouteLoggerGuard',
      'TodoPermissionGuard',
    ],
    securityRequirements: [ProcedureSecurityRequirement('bearerAuth')],
    errors: [ProcedureErrorMetadata(RpcErrorCode.notFound)],
    customMetadata: [
      ProcedureCustomMetadata(
        key: 'permissions',
        value: {
          'allOf': ['todo.write'],
        },
      ),
    ],
    parameters: [
      ProcedureParameterMetadata(
        parameterName: 'id',
        wireName: 'id',
        source: ProcedureParameterSourceKind.path,
        typeCode: 'int',
      ),
      ProcedureParameterMetadata(
        parameterName: 'input',
        wireName: 'input',
        source: ProcedureParameterSourceKind.body,
        typeCode: 'UpdateTodoDto',
      ),
    ],
  ),
  const ProcedureMetadata(
    rpcMethod: 'todo.importMany',
    controllerNamespace: 'todo',
    methodName: 'importMany',
    kind: RpcProcedureKind.clientStream,
    inputTypeCode: 'CreateTodoDto',
    outputTypeCode: 'TodoListResponseDto',
    description: 'Create a todo for each title the client streams over WebSocket, and answer with all of them once the stream ends.',
    tags: ['todo'],
    guardTypes: [
      'BasicAppJwtAuthGuard',
      'TodoRouteLoggerGuard',
      'TodoPermissionGuard',
    ],
    securityRequirements: [ProcedureSecurityRequirement('bearerAuth')],
    customMetadata: [
      ProcedureCustomMetadata(
        key: 'permissions',
        value: {
          'allOf': ['tenant.active'],
        },
      ),
    ],
    parameters: [
      ProcedureParameterMetadata(
        parameterName: 'todos',
        wireName: 'todos',
        source: ProcedureParameterSourceKind.rpcInput,
        typeCode: 'Stream<CreateTodoDto>',
      ),
    ],
  ),
  const ProcedureMetadata(
    rpcMethod: 'todo.search',
    controllerNamespace: 'todo',
    methodName: 'search',
    kind: RpcProcedureKind.bidiStream,
    inputTypeCode: 'SearchTodosDto',
    outputTypeCode: 'TodoListResponseDto',
    description: 'Answer each search text the client streams over WebSocket with the todos whose title contains it, in order.',
    tags: ['todo'],
    guardTypes: [
      'BasicAppJwtAuthGuard',
      'TodoRouteLoggerGuard',
      'TodoPermissionGuard',
    ],
    securityRequirements: [ProcedureSecurityRequirement('bearerAuth')],
    customMetadata: [
      ProcedureCustomMetadata(
        key: 'permissions',
        value: {
          'allOf': ['todo.read'],
        },
      ),
    ],
    parameters: [
      ProcedureParameterMetadata(
        parameterName: 'queries',
        wireName: 'queries',
        source: ProcedureParameterSourceKind.rpcInput,
        typeCode: 'Stream<SearchTodosDto>',
      ),
    ],
  ),
  const ProcedureMetadata(
    rpcMethod: 'todo.attach',
    controllerNamespace: 'todo',
    methodName: 'attach',
    path: RestProcedureMetadata(method: 'POST', path: '/todos/:id/attachments'),
    inputTypeCode: 'AttachTodoFileDto',
    outputTypeCode: 'TodoAttachmentResponseDto',
    description:
        'Attach an image, PDF or text file of up to 512 KiB to a todo.',
    tags: ['todo'],
    guardTypes: [
      'BasicAppJwtAuthGuard',
      'TodoRouteLoggerGuard',
      'TodoPermissionGuard',
    ],
    securityRequirements: [ProcedureSecurityRequirement('bearerAuth')],
    errors: [ProcedureErrorMetadata(RpcErrorCode.notFound)],
    customMetadata: [
      ProcedureCustomMetadata(
        key: 'permissions',
        value: {
          'allOf': ['tenant.active'],
        },
      ),
    ],
    parameters: [
      ProcedureParameterMetadata(
        parameterName: 'id',
        wireName: 'id',
        source: ProcedureParameterSourceKind.path,
        typeCode: 'int',
      ),
      ProcedureParameterMetadata(
        parameterName: 'input',
        wireName: 'input',
        source: ProcedureParameterSourceKind.body,
        typeCode: 'AttachTodoFileDto',
      ),
    ],
  ),
  const ProcedureMetadata(
    rpcMethod: 'todo.delete',
    controllerNamespace: 'todo',
    methodName: 'delete',
    path: RestProcedureMetadata(method: 'DELETE', path: '/todos/:id'),
    inputTypeCode: 'GetTodoDto',
    outputTypeCode: 'DeleteTodoResponseDto',
    description: 'Delete a todo.',
    tags: ['todo'],
    guardTypes: [
      'BasicAppJwtAuthGuard',
      'TodoRouteLoggerGuard',
      'TodoPermissionGuard',
    ],
    securityRequirements: [ProcedureSecurityRequirement('bearerAuth')],
    errors: [ProcedureErrorMetadata(RpcErrorCode.notFound)],
    customMetadata: [
      ProcedureCustomMetadata(
        key: 'permissions',
        value: {
          'allOf': ['tenant.active'],
        },
      ),
    ],
    parameters: [
      ProcedureParameterMetadata(
        parameterName: 'id',
        wireName: 'id',
        source: ProcedureParameterSourceKind.path,
        typeCode: 'int',
      ),
    ],
  ),
  const ProcedureMetadata(
    rpcMethod: 'todoAnalysis.summary',
    controllerNamespace: 'todoAnalysis',
    methodName: 'summary',
    path: RestProcedureMetadata(method: 'GET', path: '/todos/analysis/summary'),
    outputTypeCode: 'TodoAnalysisSummaryDto',
    description: 'Aggregate todo counts and completion rate.',
    tags: ['analysis'],
  ),
]);

ProcedureMetadataRegistry _$createAppModuleProcedureMetadataRegistry() =>
    _$appModuleProcedureMetadata;

ProcedureMetadataRegistry dartOrpcCreateAppModuleProcedureMetadataRegistry() =>
    _$createAppModuleProcedureMetadataRegistry();

JsonObject _$createAppModuleOpenApiDocument({OpenApiDocumentOptions? options}) {
  final effectiveOptions = options ?? const OpenApiDocumentOptions();
  return createOpenApiDocument(
    title: effectiveOptions.title ?? 'App API',
    version: effectiveOptions.version,
    description: effectiveOptions.description,
    servers: effectiveOptions.servers,
    procedures: _$createAppModuleProcedureMetadataRegistry(),
    schemas: _$createAppModuleDtoSchemaRegistry(),
    strictSchemas: effectiveOptions.strictSchemas,
  );
}

JsonObject dartOrpcCreateAppModuleOpenApiDocument({
  OpenApiDocumentOptions? options,
}) => _$createAppModuleOpenApiDocument(options: options);

Future<RpcHttpApp> _$buildAppModuleRpcApp({
  AppModuleOverrides overrides = const AppModuleOverrides(),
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
  final effectiveOpenApiTitle = effectiveOpenApi.title ?? 'App API';
  final effectiveOpenApiPath = effectiveDocs.openApiPath;
  final container = await _$createAppModuleContainer(overrides: overrides);
  final procedures = _$createAppModuleProcedureRegistryFromContainer(container);
  final restRoutes = _$createAppModuleRestRouteRegistryFromContainer(container);
  return RpcHttpApp(
    procedures: procedures,
    restRoutes: restRoutes,
    onClose: container.dispose,
    openApiDocument: _$createAppModuleOpenApiDocument(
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
      procedures: _$createAppModuleProcedureMetadataRegistry(),
      dtoSchemas: _$createAppModuleDtoSchemaRegistry(),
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

Future<RpcHttpApp> dartOrpcBuildAppModuleRpcApp({
  AppModuleOverrides overrides = const AppModuleOverrides(),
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
}) => _$buildAppModuleRpcApp(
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

DtoSchemaRegistry _$createAppModuleLocalDtoSchemaRegistry() {
  return DtoSchemaRegistry(const []);
}

DtoSchemaRegistry dartOrpcCreateAppModuleLocalDtoSchemaRegistry() =>
    _$createAppModuleLocalDtoSchemaRegistry();

DtoSchemaRegistry _$createAppModuleDtoSchemaRegistry() {
  return DtoSchemaRegistry([
    ...dartOrpcCreateDatabaseModuleLocalDtoSchemaRegistry().schemas,
    ...dartOrpcCreateAuthModuleLocalDtoSchemaRegistry().schemas,
    ...dartOrpcCreateTodoModuleLocalDtoSchemaRegistry().schemas,
    ...dartOrpcCreateTodoAnalysisModuleLocalDtoSchemaRegistry().schemas,
    ..._$createAppModuleLocalDtoSchemaRegistry().schemas,
  ]);
}

DtoSchemaRegistry dartOrpcCreateAppModuleDtoSchemaRegistry() =>
    _$createAppModuleDtoSchemaRegistry();

final LuthorDtoValidators _$appModuleDtoValidators = LuthorDtoValidators(
  _$createAppModuleDtoSchemaRegistry(),
  schemas: {'TodoResponseDto': $TodoResponseDtoSchema},
);

class AppClient {
  AppClient({required RpcClientTransports transports})
    : _transports = transports;

  final RpcClientTransports _transports;

  late final AuthClientRoot _authModuleClient = AuthClientRoot(
    transports: _transports,
  );
  late final TodoClientRoot _todoModuleClient = TodoClientRoot(
    transports: _transports,
  );
  late final TodoAnalysisClientRoot _todoAnalysisModuleClient =
      TodoAnalysisClientRoot(transports: _transports);
  late final auth = _authModuleClient.auth;
  late final todo = _todoModuleClient.todo;
  late final todoAnalysis = _todoAnalysisModuleClient.todoAnalysis;
}

extension DartOrpcAppModuleGenerated on AppModule {
  Future<RpcProcedureRegistry> procedureRegistry({
    AppModuleOverrides overrides = const AppModuleOverrides(),
  }) => dartOrpcCreateAppModuleProcedureRegistry(overrides: overrides);
  Future<RestRouteRegistry> restRouteRegistry({
    AppModuleOverrides overrides = const AppModuleOverrides(),
  }) => dartOrpcCreateAppModuleRestRouteRegistry(overrides: overrides);
  ProcedureMetadataRegistry procedureMetadata() =>
      dartOrpcCreateAppModuleProcedureMetadataRegistry();
  DtoSchemaRegistry dtoSchemaRegistry() =>
      dartOrpcCreateAppModuleDtoSchemaRegistry();
  JsonObject openApiDocument({OpenApiDocumentOptions? options}) =>
      dartOrpcCreateAppModuleOpenApiDocument(options: options);
  Future<RpcHttpApp> buildRpcApp({
    AppModuleOverrides overrides = const AppModuleOverrides(),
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
  }) => dartOrpcBuildAppModuleRpcApp(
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
  AppClient createClient({required RpcClientTransports transports}) =>
      AppClient(transports: transports);
}
