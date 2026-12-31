import 'dart:async';
import 'dart:collection';

import 'package:basic_app/database/app_database.dart';
import 'package:basic_app/modules/todo/todo_dtos.dart';
import 'package:dart_orpc/dart_orpc.dart';
import 'package:drift/drift.dart';

const _recentTodos = 5;
const _todoIdDetail = 'todoId';
const _emptyTitle = 'title must not be empty.';
const _invalidCursor = 'cursor is not a cursor from a previous page.';
const _invalidResumeCursor = 'The resume cursor is not a change sequence.';
const _expiredResumeCursor =
    'The resume cursor is older than the replayable changes; reload the todos.';
const _replayedChanges = 256;

String _todoNotFound(int id) => 'Todo $id was not found.';

RpcException _todoNotFoundError(int id) =>
    RpcException.notFound(_todoNotFound(id), details: {_todoIdDetail: id});

@Service()
final class TodoService {
  TodoService(this.db);

  final AppDatabase db;
  final StreamController<TodoChangeResponseDto> _changes =
      StreamController<TodoChangeResponseDto>.broadcast(sync: true);
  final Queue<TodoChangeResponseDto> _recentChanges = ListQueue();
  int _sequence = 0;

  Stream<TodoChangeResponseDto> watchChanges({String? after}) {
    if (after == null) return _changes.stream;
    final afterSequence = int.tryParse(after);
    if (afterSequence == null || afterSequence > _sequence) {
      throw RpcException.badRequest(_invalidResumeCursor);
    }
    final oldest = _recentChanges.firstOrNull?.sequence ?? _sequence + 1;
    if (afterSequence < oldest - 1) {
      throw RpcException.conflict(_expiredResumeCursor);
    }
    final missed = [
      for (final change in _recentChanges)
        if (change.sequence > afterSequence) change,
    ];
    return Stream.multi((controller) {
      missed.forEach(controller.add);
      final live = _changes.stream.listen(controller.add);
      controller
        ..onPause = live.pause
        ..onResume = live.resume
        ..onCancel = live.cancel;
    });
  }

  void _publish(TodoChangeType type, TodoResponseDto todo) {
    final change = TodoChangeResponseDto(
      sequence: ++_sequence,
      type: type,
      todo: todo,
    );
    _recentChanges.add(change);
    if (_recentChanges.length > _replayedChanges) _recentChanges.removeFirst();
    _changes.add(change);
  }

  Stream<TodoResponseDto> watchSnapshot(
    RpcCancellationSignal cancellation,
  ) async* {
    final snapshot = await list();
    for (final todo in snapshot.items) {
      cancellation.throwIfCancelled();
      yield todo;
    }
  }

  Future<TodoListResponseDto> list() async {
    final rows = await db.select(db.todos).get();
    return TodoListResponseDto(items: [for (final row in rows) _toDto(row)]);
  }

  Future<List<TodoResponseDto>> recent() async {
    final rows =
        await (db.select(db.todos)
              ..orderBy([(todo) => OrderingTerm.desc(todo.id)])
              ..limit(_recentTodos))
            .get();
    return [for (final row in rows) _toDto(row)];
  }

  Future<CursorPage<TodoResponseDto>> page({
    required int limit,
    String? cursor,
  }) async {
    final afterId = cursor == null ? 0 : int.tryParse(cursor);
    if (afterId == null || afterId < 0) {
      throw RpcException.badRequest(_invalidCursor);
    }
    final rows =
        await (db.select(db.todos)
              ..where((t) => t.id.isBiggerThanValue(afterId))
              ..orderBy([(t) => OrderingTerm.asc(t.id)])
              ..limit(limit + 1))
            .get();
    return CursorPage.fromOverfetch(
      [for (final row in rows) _toDto(row)],
      limit: limit,
      cursorOf: (todo) => '${todo.id}',
    );
  }

  Future<TodoResponseDto> getById(int id) async {
    final row = await (db.select(
      db.todos,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (row == null) {
      throw _todoNotFoundError(id);
    }
    return _toDto(row);
  }

  Future<TodoListResponseDto> importMany(Stream<String> titles) async {
    final created = <TodoResponseDto>[];
    await for (final title in titles) {
      created.add(await create(title));
    }
    return TodoListResponseDto(items: created);
  }

  Future<TodoListResponseDto> search(String text) async {
    final rows =
        await (db.select(db.todos)
              ..where((todo) => todo.title.contains(text))
              ..orderBy([(todo) => OrderingTerm.asc(todo.id)]))
            .get();
    return TodoListResponseDto(items: [for (final row in rows) _toDto(row)]);
  }

  Future<TodoResponseDto> create(String title) async {
    final id = await db
        .into(db.todos)
        .insert(TodosCompanion.insert(title: title));
    final todo = await getById(id);
    _publish(TodoChangeType.created, todo);
    return todo;
  }

  Future<TodoResponseDto> update({
    required int id,
    String? title,
    bool? completed,
  }) async {
    await getById(id);
    if (title == null && completed == null) {
      return getById(id);
    }
    if (title != null && title.isEmpty) {
      throw RpcException.badRequest(_emptyTitle);
    }
    await (db.update(db.todos)..where((t) => t.id.equals(id))).write(
      TodosCompanion(
        title: title == null ? const Value.absent() : Value(title),
        completed: completed == null ? const Value.absent() : Value(completed),
      ),
    );
    final todo = await getById(id);
    _publish(TodoChangeType.updated, todo);
    return todo;
  }

  Future<DeleteTodoResponseDto> deleteById(int id) async {
    final todo = await getById(id);
    final deleted = await (db.delete(
      db.todos,
    )..where((t) => t.id.equals(id))).go();
    if (deleted == 0) {
      throw _todoNotFoundError(id);
    }
    _publish(TodoChangeType.deleted, todo);
    return const DeleteTodoResponseDto();
  }

  Future<TodoAttachmentResponseDto> attach(int id, RpcFile file) async {
    await getById(id);
    return TodoAttachmentResponseDto(
      todoId: id,
      filename: file.filename,
      contentType: file.contentType,
      size: file.length,
    );
  }

  TodoResponseDto _toDto(Todo row) {
    return TodoResponseDto(
      id: row.id,
      title: row.title,
      completed: row.completed,
      createdAt: row.createdAt,
    );
  }
}
