// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// **************************************************************************
// RpcModuleGenerator
// **************************************************************************

// ignore_for_file: unnecessary_import

export 'package:basic_app/modules/todo/todo_dtos.dart';
export 'package:basic_app/modules/todo/todo_module.dart';

import 'package:basic_app/database/app_database.dart';
import 'package:basic_app/guard/jwt_auth_guard.dart';
import 'package:basic_app/guard/logger_guard.dart';
import 'package:basic_app/guard/permission_guard.dart';
import 'package:basic_app/modules/todo/todo_controller.dart';
import 'package:basic_app/modules/todo/todo_dtos.dart';
import 'package:basic_app/modules/todo/todo_module.dart';
import 'package:basic_app/modules/todo/todo_service.dart';
import 'package:dart_orpc/dart_orpc.dart';

/// Replacements for the providers of an app built from
/// [TodoModule], for tests.
///
/// Each field that is set replaces that provider for everything
/// that depends on it. The app does not build, initialize or
/// dispose a replacement: whoever passes it owns it.
final class TodoModuleOverrides {
  const TodoModuleOverrides({
    this.todoService,
    this.basicAppJwtAuthGuard,
    this.todoRouteLoggerGuard,
    this.todoPermissionGuard,
  });

  final TodoService? todoService;
  final BasicAppJwtAuthGuard? basicAppJwtAuthGuard;
  final TodoRouteLoggerGuard? todoRouteLoggerGuard;
  final TodoPermissionGuard? todoPermissionGuard;
}

class _$TodoModuleContainer {
  _$TodoModuleContainer(
    this._scope, {
    required this.todoService,
    required this.basicAppJwtAuthGuard,
    required this.todoRouteLoggerGuard,
    required this.todoPermissionGuard,
    required this.appDatabase,
    required this.todoController,
  });

  final RpcProviderScope _scope;

  final TodoService todoService;

  final BasicAppJwtAuthGuard basicAppJwtAuthGuard;

  final TodoRouteLoggerGuard todoRouteLoggerGuard;

  final TodoPermissionGuard todoPermissionGuard;

  final AppDatabase appDatabase;

  final TodoController todoController;

  /// Disposes what the container built, in reverse build order.
  Future<void> dispose() => _scope.dispose();
}

Future<_$TodoModuleContainer> _$createTodoModuleContainer({
  required AppDatabase appDatabase,
  TodoModuleOverrides overrides = const TodoModuleOverrides(),
}) => RpcProviderScope.build((scope) async {
  final todoService =
      overrides.todoService ?? await scope.own(TodoService(appDatabase));
  final basicAppJwtAuthGuard =
      overrides.basicAppJwtAuthGuard ?? await scope.own(BasicAppJwtAuthGuard());
  final todoRouteLoggerGuard =
      overrides.todoRouteLoggerGuard ?? await scope.own(TodoRouteLoggerGuard());
  final todoPermissionGuard =
      overrides.todoPermissionGuard ?? await scope.own(TodoPermissionGuard());
  final todoController = await scope.own(TodoController(todoService));
  return _$TodoModuleContainer(
    scope,
    todoService: todoService,
    basicAppJwtAuthGuard: basicAppJwtAuthGuard,
    todoRouteLoggerGuard: todoRouteLoggerGuard,
    todoPermissionGuard: todoPermissionGuard,
    appDatabase: appDatabase,
    todoController: todoController,
  );
});

RpcProcedureRegistry _$createTodoModuleProcedureRegistryFromContainer(
  _$TodoModuleContainer container,
) {
  final metadataRegistry = _$todoModuleProcedureMetadata;
  return RpcProcedureRegistry([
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
            validateJson: (json) => _$todoModuleDtoValidators.validateJson(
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
        validate: (json) => _$todoModuleDtoValidators.validate(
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
  ]);
}

/// Builds the providers and returns the procedures; nothing disposes
/// the providers. Use `buildRpcApp`, whose `close` does, to manage them.
Future<RpcProcedureRegistry> _$createTodoModuleProcedureRegistry({
  required AppDatabase appDatabase,
  TodoModuleOverrides overrides = const TodoModuleOverrides(),
}) async => _$createTodoModuleProcedureRegistryFromContainer(
  await _$createTodoModuleContainer(
    appDatabase: appDatabase,
    overrides: overrides,
  ),
);

Future<RpcProcedureRegistry> dartOrpcCreateTodoModuleProcedureRegistry({
  required AppDatabase appDatabase,
  TodoModuleOverrides overrides = const TodoModuleOverrides(),
}) => _$createTodoModuleProcedureRegistry(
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
_$createTodoModuleRuntime({
  required AppDatabase appDatabase,
  TodoModuleOverrides overrides = const TodoModuleOverrides(),
}) async {
  final container = await _$createTodoModuleContainer(
    appDatabase: appDatabase,
    overrides: overrides,
  );
  return (
    procedures: _$createTodoModuleProcedureRegistryFromContainer(container),
    restRoutes: _$createTodoModuleRestRouteRegistryFromContainer(container),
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
dartOrpcCreateTodoModuleRuntime({
  required AppDatabase appDatabase,
  TodoModuleOverrides overrides = const TodoModuleOverrides(),
}) => _$createTodoModuleRuntime(appDatabase: appDatabase, overrides: overrides);

RestRouteRegistry _$createTodoModuleRestRouteRegistryFromContainer(
  _$TodoModuleContainer container,
) {
  final metadataRegistry = _$todoModuleProcedureMetadata;
  return RestRouteRegistry([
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
          validateJson: (json) => _$todoModuleDtoValidators.validateJson(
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
              validate: (json) => _$todoModuleDtoValidators.validate(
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
  ]);
}

/// Builds the providers and returns the REST routes; nothing disposes
/// the providers. Use `buildRpcApp`, whose `close` does, to manage them.
Future<RestRouteRegistry> _$createTodoModuleRestRouteRegistry({
  required AppDatabase appDatabase,
  TodoModuleOverrides overrides = const TodoModuleOverrides(),
}) async => _$createTodoModuleRestRouteRegistryFromContainer(
  await _$createTodoModuleContainer(
    appDatabase: appDatabase,
    overrides: overrides,
  ),
);

Future<RestRouteRegistry> dartOrpcCreateTodoModuleRestRouteRegistry({
  required AppDatabase appDatabase,
  TodoModuleOverrides overrides = const TodoModuleOverrides(),
}) => _$createTodoModuleRestRouteRegistry(
  appDatabase: appDatabase,
  overrides: overrides,
);

final ProcedureMetadataRegistry _$todoModuleProcedureMetadata =
    ProcedureMetadataRegistry([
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
        path: RestProcedureMetadata(
          method: 'POST',
          path: '/todos/:id/attachments',
        ),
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
    ]);

ProcedureMetadataRegistry _$createTodoModuleProcedureMetadataRegistry() =>
    _$todoModuleProcedureMetadata;

ProcedureMetadataRegistry dartOrpcCreateTodoModuleProcedureMetadataRegistry() =>
    _$createTodoModuleProcedureMetadataRegistry();

JsonObject _$createTodoModuleOpenApiDocument({
  OpenApiDocumentOptions? options,
}) {
  final effectiveOptions = options ?? const OpenApiDocumentOptions();
  return createOpenApiDocument(
    title: effectiveOptions.title ?? 'Todo API',
    version: effectiveOptions.version,
    description: effectiveOptions.description,
    servers: effectiveOptions.servers,
    procedures: _$createTodoModuleProcedureMetadataRegistry(),
    schemas: _$createTodoModuleDtoSchemaRegistry(),
    strictSchemas: effectiveOptions.strictSchemas,
  );
}

JsonObject dartOrpcCreateTodoModuleOpenApiDocument({
  OpenApiDocumentOptions? options,
}) => _$createTodoModuleOpenApiDocument(options: options);

Future<RpcHttpApp> _$buildTodoModuleRpcApp({
  required AppDatabase appDatabase,
  TodoModuleOverrides overrides = const TodoModuleOverrides(),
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
  final effectiveOpenApiTitle = effectiveOpenApi.title ?? 'Todo API';
  final effectiveOpenApiPath = effectiveDocs.openApiPath;
  final container = await _$createTodoModuleContainer(
    appDatabase: appDatabase,
    overrides: overrides,
  );
  final procedures = _$createTodoModuleProcedureRegistryFromContainer(
    container,
  );
  final restRoutes = _$createTodoModuleRestRouteRegistryFromContainer(
    container,
  );
  return RpcHttpApp(
    procedures: procedures,
    restRoutes: restRoutes,
    onClose: container.dispose,
    openApiDocument: _$createTodoModuleOpenApiDocument(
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
      procedures: _$createTodoModuleProcedureMetadataRegistry(),
      dtoSchemas: _$createTodoModuleDtoSchemaRegistry(),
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

Future<RpcHttpApp> dartOrpcBuildTodoModuleRpcApp({
  required AppDatabase appDatabase,
  TodoModuleOverrides overrides = const TodoModuleOverrides(),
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
}) => _$buildTodoModuleRpcApp(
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

DtoSchemaRegistry _$createTodoModuleLocalDtoSchemaRegistry() {
  return DtoSchemaRegistry(const [
    DtoSchemaMetadata(
      name: 'AttachTodoFileDto',
      fields: [
        DtoFieldMetadata(wireName: 'id', type: DtoIntegerType()),
        DtoFieldMetadata(
          wireName: 'file',
          type: DtoFileType(
            maxBytes: 524288,
            contentTypes: ['image/*', 'application/pdf', 'text/plain'],
          ),
        ),
      ],
    ),
    DtoSchemaMetadata(
      name: 'CreateTodoDto',
      fields: [
        DtoFieldMetadata(
          wireName: 'title',
          type: DtoStringType(),
          constraints: DtoFieldConstraints(min: 1),
        ),
      ],
      unknownKeys: DtoUnknownKeys.strict,
    ),
    DtoSchemaMetadata(
      name: 'CursorPageTodoResponseDto',
      typeCode: 'CursorPage<TodoResponseDto>',
      fields: [
        DtoFieldMetadata(
          wireName: 'items',
          type: DtoListType(DtoObjectType('TodoResponseDto')),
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
      name: 'DeleteTodoResponseDto',
      fields: [
        DtoFieldMetadata(
          wireName: 'deleted',
          type: DtoBooleanType(),
          required: false,
          defaultValue: true,
        ),
      ],
    ),
    DtoSchemaMetadata(
      name: 'GetTodoDto',
      fields: [DtoFieldMetadata(wireName: 'id', type: DtoIntegerType())],
      unknownKeys: DtoUnknownKeys.strict,
    ),
    DtoSchemaMetadata(
      name: 'SearchTodosDto',
      fields: [DtoFieldMetadata(wireName: 'text', type: DtoStringType())],
      unknownKeys: DtoUnknownKeys.strict,
    ),
    DtoSchemaMetadata(
      name: 'TodoAttachmentResponseDto',
      fields: [
        DtoFieldMetadata(wireName: 'todoId', type: DtoIntegerType()),
        DtoFieldMetadata(wireName: 'filename', type: DtoStringType()),
        DtoFieldMetadata(wireName: 'contentType', type: DtoStringType()),
        DtoFieldMetadata(wireName: 'size', type: DtoIntegerType()),
      ],
      unknownKeys: DtoUnknownKeys.strict,
    ),
    DtoSchemaMetadata(
      name: 'TodoChangeResponseDto',
      fields: [
        DtoFieldMetadata(wireName: 'sequence', type: DtoIntegerType()),
        DtoFieldMetadata(
          wireName: 'type',
          type: DtoEnumType(['created', 'updated', 'deleted']),
        ),
        DtoFieldMetadata(
          wireName: 'todo',
          type: DtoObjectType('TodoResponseDto'),
        ),
      ],
    ),
    DtoSchemaMetadata(
      name: 'TodoListResponseDto',
      fields: [
        DtoFieldMetadata(
          wireName: 'items',
          type: DtoListType(DtoObjectType('TodoResponseDto')),
        ),
      ],
    ),
    DtoSchemaMetadata(
      name: 'TodoMetadataDto',
      fields: [
        DtoFieldMetadata(wireName: 'priority', type: DtoStringType()),
        DtoFieldMetadata(wireName: 'tags', type: DtoListType(DtoStringType())),
      ],
    ),
    DtoSchemaMetadata(
      name: 'TodoPageQueryDto',
      fields: [
        DtoFieldMetadata(
          wireName: 'cursor',
          type: DtoStringType(),
          nullable: true,
          required: false,
        ),
        DtoFieldMetadata(
          wireName: 'limit',
          type: DtoIntegerType(),
          required: false,
          constraints: DtoFieldConstraints(min: 1, max: 100),
          defaultValue: 20,
        ),
      ],
      unknownKeys: DtoUnknownKeys.strict,
    ),
    DtoSchemaMetadata(
      name: 'TodoResponseDto',
      fields: [
        DtoFieldMetadata(wireName: 'id', type: DtoIntegerType()),
        DtoFieldMetadata(
          wireName: 'title',
          type: DtoStringType(),
          constraints: DtoFieldConstraints(min: 1),
        ),
        DtoFieldMetadata(wireName: 'completed', type: DtoBooleanType()),
        DtoFieldMetadata(
          wireName: 'createdAt',
          type: DtoStringType(),
          constraints: DtoFieldConstraints(format: DtoStringFormat.dateTime),
        ),
        DtoFieldMetadata(
          wireName: 'metadata',
          type: DtoObjectType('TodoMetadataDto'),
          nullable: true,
          required: false,
        ),
      ],
    ),
    DtoSchemaMetadata(
      name: 'UpdateTodoDto',
      fields: [
        DtoFieldMetadata(wireName: 'id', type: DtoIntegerType()),
        DtoFieldMetadata(
          wireName: 'title',
          type: DtoStringType(),
          nullable: true,
          required: false,
        ),
        DtoFieldMetadata(
          wireName: 'completed',
          type: DtoBooleanType(),
          nullable: true,
          required: false,
        ),
      ],
      unknownKeys: DtoUnknownKeys.strict,
    ),
  ]);
}

DtoSchemaRegistry dartOrpcCreateTodoModuleLocalDtoSchemaRegistry() =>
    _$createTodoModuleLocalDtoSchemaRegistry();

DtoSchemaRegistry _$createTodoModuleDtoSchemaRegistry() {
  return DtoSchemaRegistry([
    ..._$createTodoModuleLocalDtoSchemaRegistry().schemas,
  ]);
}

DtoSchemaRegistry dartOrpcCreateTodoModuleDtoSchemaRegistry() =>
    _$createTodoModuleDtoSchemaRegistry();

final LuthorDtoValidators _$todoModuleDtoValidators = LuthorDtoValidators(
  _$createTodoModuleDtoSchemaRegistry(),
  schemas: {'TodoResponseDto': $TodoResponseDtoSchema},
);

class TodoClientRoot {
  TodoClientRoot({required RpcClientTransports transports})
    : _transports = transports;

  final RpcClientTransports _transports;

  late final todo = TodoClient(_transports);
}

class TodoClient {
  TodoClient(this._transports);

  final RpcClientTransports _transports;

  Future<TodoListResponseDto> list({RpcCallOptions? options}) {
    return RpcCaller(_transports.requireUnary('todo.list'))
        .call<TodoListResponseDto>(
          method: 'todo.list',
          options: options,
          decode: (json) => TodoListResponseDto.fromJson(
            Map<String, dynamic>.from(
              expectJsonObject(json, context: 'RPC response for "todo.list"'),
            ),
          ),
        );
  }

  Future<CursorPage<TodoResponseDto>> page(
    TodoPageQueryDto input, {
    RpcCallOptions? options,
  }) {
    return RpcCaller(_transports.requireUnary('todo.page'))
        .call<CursorPage<TodoResponseDto>>(
          method: 'todo.page',
          input: input.toJson(),
          options: options,
          decode: (json) => CursorPage<TodoResponseDto>.fromJson(
            expectJsonObject(json, context: 'RPC response for "todo.page"'),
            (json) => TodoResponseDto.fromJson(
              expectJsonObject(json, context: 'RPC response for "todo.page"'),
            ),
          ),
        );
  }

  Future<List<TodoResponseDto>> recent({RpcCallOptions? options}) {
    return RpcCaller(
      _transports.requireUnary('todo.recent'),
    ).call<List<TodoResponseDto>>(
      method: 'todo.recent',
      options: options,
      decode: (json) => [
        for (final item in expectJsonList(
          json,
          context: 'RPC response for "todo.recent"',
        ))
          TodoResponseDto.fromJson(
            Map<String, dynamic>.from(
              expectJsonObject(item, context: 'RPC response for "todo.recent"'),
            ),
          ),
      ],
    );
  }

  Stream<TodoResponseDto> watch({RpcCallOptions? options}) {
    return RpcStreamCaller(_transports.requireStreaming('todo.watch'))
        .call<TodoResponseDto>(
          method: 'todo.watch',
          options: options,
          decode: (json) => TodoResponseDto.fromJson(
            Map<String, dynamic>.from(
              expectJsonObject(json, context: 'RPC response for "todo.watch"'),
            ),
          ),
        );
  }

  Stream<TodoChangeResponseDto> watchLive({RpcCallOptions? options}) {
    return RpcStreamCaller(
      _transports.requireStreaming('todo.watchLive'),
    ).call<TodoChangeResponseDto>(
      method: 'todo.watchLive',
      options: options,
      decode: (json) => TodoChangeResponseDto.fromJson(
        Map<String, dynamic>.from(
          expectJsonObject(json, context: 'RPC response for "todo.watchLive"'),
        ),
      ),
    );
  }

  Future<TodoResponseDto> getById(GetTodoDto input, {RpcCallOptions? options}) {
    return RpcCaller(
      _transports.requireUnary('todo.getById'),
    ).call<TodoResponseDto>(
      method: 'todo.getById',
      input: input.toJson(),
      options: options,
      decode: (json) => TodoResponseDto.fromJson(
        Map<String, dynamic>.from(
          expectJsonObject(json, context: 'RPC response for "todo.getById"'),
        ),
      ),
    );
  }

  Stream<TodoResponseDto> watchById(
    GetTodoDto input, {
    RpcCallOptions? options,
  }) {
    return RpcStreamCaller(
      _transports.requireStreaming('todo.watchById'),
    ).call<TodoResponseDto>(
      method: 'todo.watchById',
      input: input.toJson(),
      options: options,
      decode: (json) => TodoResponseDto.fromJson(
        Map<String, dynamic>.from(
          expectJsonObject(json, context: 'RPC response for "todo.watchById"'),
        ),
      ),
    );
  }

  Future<TodoResponseDto> create(
    CreateTodoDto input, {
    RpcCallOptions? options,
  }) {
    return RpcCaller(_transports.requireUnary('todo.create'))
        .call<TodoResponseDto>(
          method: 'todo.create',
          input: input.toJson(),
          options: options,
          decode: (json) => TodoResponseDto.fromJson(
            Map<String, dynamic>.from(
              expectJsonObject(json, context: 'RPC response for "todo.create"'),
            ),
          ),
        );
  }

  Future<TodoResponseDto> update(
    UpdateTodoDto input, {
    RpcCallOptions? options,
  }) {
    return RpcCaller(_transports.requireUnary('todo.update'))
        .call<TodoResponseDto>(
          method: 'todo.update',
          input: input.toJson(),
          options: options,
          decode: (json) => TodoResponseDto.fromJson(
            Map<String, dynamic>.from(
              expectJsonObject(json, context: 'RPC response for "todo.update"'),
            ),
          ),
        );
  }

  Future<TodoListResponseDto> importMany(
    Stream<CreateTodoDto> todos, {
    RpcCallOptions? options,
  }) {
    return RpcInputStreamCaller(
      _transports.requireInputStreaming('todo.importMany'),
    ).clientStream<TodoListResponseDto>(
      method: 'todo.importMany',
      inputs: todos.map((input) => input.toJson()),
      options: options,
      decode: (json) => TodoListResponseDto.fromJson(
        Map<String, dynamic>.from(
          expectJsonObject(json, context: 'RPC response for "todo.importMany"'),
        ),
      ),
    );
  }

  Stream<TodoListResponseDto> search(
    Stream<SearchTodosDto> queries, {
    RpcCallOptions? options,
  }) {
    return RpcInputStreamCaller(
      _transports.requireInputStreaming('todo.search'),
    ).bidiStream<TodoListResponseDto>(
      method: 'todo.search',
      inputs: queries.map((input) => input.toJson()),
      options: options,
      decode: (json) => TodoListResponseDto.fromJson(
        Map<String, dynamic>.from(
          expectJsonObject(json, context: 'RPC response for "todo.search"'),
        ),
      ),
    );
  }

  Future<TodoAttachmentResponseDto> attach(
    AttachTodoFileDto input, {
    RpcCallOptions? options,
  }) {
    return RpcCaller(_transports.requireUnary('todo.attach'))
        .call<TodoAttachmentResponseDto>(
          method: 'todo.attach',
          input: input.toJson(),
          options: options,
          decode: (json) => TodoAttachmentResponseDto.fromJson(
            Map<String, dynamic>.from(
              expectJsonObject(json, context: 'RPC response for "todo.attach"'),
            ),
          ),
        );
  }

  Future<DeleteTodoResponseDto> delete(
    GetTodoDto input, {
    RpcCallOptions? options,
  }) {
    return RpcCaller(_transports.requireUnary('todo.delete'))
        .call<DeleteTodoResponseDto>(
          method: 'todo.delete',
          input: input.toJson(),
          options: options,
          decode: (json) => DeleteTodoResponseDto.fromJson(
            Map<String, dynamic>.from(
              expectJsonObject(json, context: 'RPC response for "todo.delete"'),
            ),
          ),
        );
  }
}

extension DartOrpcTodoModuleGenerated on TodoModule {
  Future<RpcProcedureRegistry> procedureRegistry({
    required AppDatabase appDatabase,
    TodoModuleOverrides overrides = const TodoModuleOverrides(),
  }) => dartOrpcCreateTodoModuleProcedureRegistry(
    appDatabase: appDatabase,
    overrides: overrides,
  );
  Future<RestRouteRegistry> restRouteRegistry({
    required AppDatabase appDatabase,
    TodoModuleOverrides overrides = const TodoModuleOverrides(),
  }) => dartOrpcCreateTodoModuleRestRouteRegistry(
    appDatabase: appDatabase,
    overrides: overrides,
  );
  ProcedureMetadataRegistry procedureMetadata() =>
      dartOrpcCreateTodoModuleProcedureMetadataRegistry();
  DtoSchemaRegistry dtoSchemaRegistry() =>
      dartOrpcCreateTodoModuleDtoSchemaRegistry();
  JsonObject openApiDocument({OpenApiDocumentOptions? options}) =>
      dartOrpcCreateTodoModuleOpenApiDocument(options: options);
  Future<RpcHttpApp> buildRpcApp({
    required AppDatabase appDatabase,
    TodoModuleOverrides overrides = const TodoModuleOverrides(),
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
  }) => dartOrpcBuildTodoModuleRpcApp(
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
  TodoClientRoot createClient({required RpcClientTransports transports}) =>
      TodoClientRoot(transports: transports);
}
