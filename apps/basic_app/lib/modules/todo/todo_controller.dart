import 'package:basic_app/guard/jwt_auth_guard.dart';
import 'package:basic_app/guard/logger_guard.dart';
import 'package:basic_app/guard/permission_guard.dart';
import 'package:basic_app/modules/todo/todo_dtos.dart';
import 'package:basic_app/modules/todo/todo_service.dart';
import 'package:dart_orpc/dart_orpc.dart';

@BearerAuth(guard: BasicAppJwtAuthGuard)
@UseGuards([BasicAppJwtAuthGuard, TodoRouteLoggerGuard, TodoPermissionGuard])
@Controller('todo')
final class TodoController {
  TodoController(this.todoService);

  final TodoService todoService;

  @RequirePermissions(allOf: ['todo.read'])
  @RpcMethod(
    name: 'list',
    path: RestMapping.get('/todos'),
    description: 'List all todos.',
    tags: ['todo'],
  )
  Future<TodoListResponseDto> list(RpcContext _) {
    return todoService.list();
  }

  @RequirePermissions(allOf: ['todo.read'])
  @RpcMethod(
    name: 'page',
    path: RestMapping.get('/todos/page'),
    description: 'List todos a page at a time, oldest first.',
    tags: ['todo'],
  )
  Future<CursorPage<TodoResponseDto>> page(
    RpcContext _,
    @RpcInput() TodoPageQueryDto input,
  ) {
    return todoService.page(cursor: input.cursor, limit: input.limit);
  }

  @RequirePermissions(allOf: ['todo.read'])
  @RpcMethod(
    name: 'recent',
    path: RestMapping.get('/todos/recent'),
    description: 'List the last todos created, newest first.',
    tags: ['todo'],
  )
  Future<List<TodoResponseDto>> recent(RpcContext _) {
    return todoService.recent();
  }

  @RequirePermissions(allOf: ['todo.read'])
  @RpcMethod(
    name: 'watch',
    path: RestMapping.sse('/todos/events'),
    description: 'Stream the current todo snapshot as validated events.',
    tags: ['todo'],
  )
  Stream<TodoResponseDto> watch(RpcContext context) {
    return todoService.watchSnapshot(context.cancellation);
  }

  @RequirePermissions(allOf: ['todo.read'])
  @ResumableStream(cursor: 'sequence')
  @RpcMethod(
    name: 'watchLive',
    path: RestMapping.sse('/todos/live-events'),
    description:
        'Stream todo create, update, and delete events as they happen. '
        'Reconnecting clients resume after the last sequence they saw.',
    tags: ['todo'],
    errors: [RpcErrorCode.badRequest, RpcErrorCode.conflict],
  )
  Stream<TodoChangeResponseDto> watchLive(RpcContext context) {
    return todoService.watchChanges(after: context.resumeCursor);
  }

  @RequirePermissions(allOf: ['todo.read'])
  @RpcMethod(
    name: 'getById',
    path: RestMapping.get('/todos/:id'),
    description: 'Get a single todo by id.',
    tags: ['todo'],
    errors: [RpcErrorCode.notFound],
  )
  Future<TodoResponseDto> getById(RpcContext _, @RpcInput() GetTodoDto input) {
    return todoService.getById(input.id);
  }

  @RequirePermissions(allOf: ['todo.read'])
  @RpcMethod(
    name: 'watchById',
    path: RestMapping.sse('/todos/:id/events'),
    description: 'Stream the current state of a single todo.',
    tags: ['todo'],
    errors: [RpcErrorCode.notFound],
  )
  Stream<TodoResponseDto> watchById(
    RpcContext _,
    @RpcInput() GetTodoDto input,
  ) async* {
    yield await todoService.getById(input.id);
  }

  @RequirePermissions(allOf: ['tenant.active'])
  @RpcMethod(
    name: 'create',
    path: RestMapping.post('/todos'),
    summary: 'Create a todo',
    description: 'Create a todo.',
    tags: ['todo'],
    examples: [
      RpcExample(
        'groceries',
        input: {'title': 'Buy milk'},
        output: {'id': 1, 'title': 'Buy milk', 'completed': false},
      ),
    ],
  )
  Future<TodoResponseDto> create(
    RpcContext _,
    @RpcInput() CreateTodoDto input,
  ) {
    return todoService.create(input.title);
  }

  @RequirePermissions(allOf: ['todo.write'])
  @RpcMethod(
    name: 'update',
    path: RestMapping.patch('/todos/:id'),
    description: 'Update a todo.',
    tags: ['todo'],
    errors: [RpcErrorCode.notFound],
  )
  Future<TodoResponseDto> update(
    RpcContext _,
    @RpcInput() UpdateTodoDto input,
  ) {
    return todoService.update(
      id: input.id,
      title: input.title,
      completed: input.completed,
    );
  }

  @RequirePermissions(allOf: ['tenant.active'])
  @RpcMethod(
    name: 'importMany',
    description:
        'Create a todo for each title the client streams over WebSocket, '
        'and answer with all of them once the stream ends.',
    tags: ['todo'],
  )
  Future<TodoListResponseDto> importMany(
    RpcContext _,
    @RpcInput() Stream<CreateTodoDto> todos,
  ) {
    return todoService.importMany(todos.map((todo) => todo.title));
  }

  @RequirePermissions(allOf: ['todo.read'])
  @RpcMethod(
    name: 'search',
    description:
        'Answer each search text the client streams over WebSocket with the '
        'todos whose title contains it, in order.',
    tags: ['todo'],
  )
  Stream<TodoListResponseDto> search(
    RpcContext _,
    @RpcInput() Stream<SearchTodosDto> queries,
  ) {
    return queries.asyncMap((query) => todoService.search(query.text));
  }

  @RequirePermissions(allOf: ['tenant.active'])
  @RpcMethod(
    name: 'attach',
    path: RestMapping.post('/todos/:id/attachments'),
    description:
        'Attach an image, PDF or text file of up to 512 KiB to a todo.',
    tags: ['todo'],
    errors: [RpcErrorCode.notFound],
  )
  Future<TodoAttachmentResponseDto> attach(
    RpcContext _,
    @RpcInput() AttachTodoFileDto input,
  ) {
    return todoService.attach(input.id, input.file);
  }

  @RequirePermissions(allOf: ['tenant.active'])
  @RpcMethod(
    name: 'delete',
    path: RestMapping.delete('/todos/:id'),
    description: 'Delete a todo.',
    tags: ['todo'],
    errors: [RpcErrorCode.notFound],
  )
  Future<DeleteTodoResponseDto> delete(
    RpcContext _,
    @RpcInput() GetTodoDto input,
  ) {
    return todoService.deleteById(input.id);
  }
}
