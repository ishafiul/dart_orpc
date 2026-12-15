import 'dart:io';

import 'package:basic_app/database/app_database.dart';
import 'package:basic_app/environment/app_env.dart';
import 'package:basic_app/modules/todo/todo_module.orpc.dart';
import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:dart_orpc/dart_orpc.dart';
import 'package:dart_orpc/testing.dart';
import 'package:test/test.dart';

void main() {
  late AppDatabase database;
  late TodoClientRoot client;

  setUp(() async {
    final directory = Directory.systemTemp.createTempSync('basic-app-memory');
    addTearDown(() => directory.deleteSync(recursive: true));
    database = AppDatabase.atPath('${directory.path}/todos.db');
    addTearDown(database.close);
    final env = AppEnv.fromMap({
      'JWT_SECRET': 'in-memory-secret-of-at-least-32-bytes',
    });
    final token = JWT(
      {
        'sub': 'test-user',
        'permissions': ['todo.read', 'todo.write', 'tenant.active'],
      },
      issuer: env.jwtIssuer,
    ).sign(SecretKey(env.jwtSecret), expiresIn: env.jwtLifetime);
    final app = await const TodoModule().buildRpcApp(
      appDatabase: database,
      bindings: const RpcContextBindings.empty().withValue(appEnvKey, env),
    );
    addTearDown(app.close);
    client = const TodoModule().createClient(
      transports: RpcClientTransports.duplex(
        InMemoryRpcTransport(app, headers: {'authorization': 'Bearer $token'}),
      ),
    );
  });

  test('Given the generated client on an in-memory transport When todos are created and read Then it works without a server', () async {
    final created = await client.todo.create(
      const CreateTodoDto(title: 'In memory'),
    );

    final fetched = await client.todo.getById(GetTodoDto(id: created.id));
    final listed = await client.todo.list();

    expect(fetched.title, 'In memory');
    expect(listed.items.map((todo) => todo.id), [created.id]);
  });

  test('Given the generated client on an in-memory transport When a todo is missing Then it gets NOT_FOUND', () {
    expect(
      client.todo.getById(const GetTodoDto(id: 404)),
      throwsA(
        isA<RpcException>().having(
          (error) => error.code,
          'code',
          RpcErrorCode.notFound,
        ),
      ),
    );
  });

  test('Given the generated client on an in-memory transport When it watches todos Then it gets the snapshot stream', () async {
    final created = await client.todo.create(
      const CreateTodoDto(title: 'Streamed'),
    );

    final first = await client.todo.watchById(GetTodoDto(id: created.id)).first;

    expect(first.title, 'Streamed');
  });

  test('Given more todos than one page When the client pages through them Then each page continues after the last', () async {
    for (final title in ['one', 'two', 'three']) {
      await client.todo.create(CreateTodoDto(title: title));
    }

    final first = await client.todo.page(const TodoPageQueryDto(limit: 2));
    final second = await client.todo.page(
      TodoPageQueryDto(cursor: first.nextCursor, limit: 2),
    );

    expect(first.items.map((todo) => todo.title), ['one', 'two']);
    expect(first.hasMore, isTrue);
    expect(second.items.map((todo) => todo.title), ['three']);
    expect(second.nextCursor, isNull);
  });

  test('Given a cursor that no page returned When the client pages Then it gets BAD_REQUEST', () {
    expect(
      client.todo.page(const TodoPageQueryDto(cursor: 'not-a-cursor')),
      throwsA(
        isA<RpcException>().having(
          (error) => error.code,
          'code',
          RpcErrorCode.badRequest,
        ),
      ),
    );
  });
}
