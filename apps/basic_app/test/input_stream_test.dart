import 'dart:async';
import 'dart:io';

import 'package:basic_app/database/app_database.dart';
import 'package:basic_app/environment/app_env.dart';
import 'package:basic_app/modules/todo/todo_module.orpc.dart';
import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:dart_orpc/dart_orpc.dart';
import 'package:dart_orpc/testing.dart';
import 'package:test/test.dart';

const _secret = 'input-stream-secret-of-at-least-32-bytes';
const _deadline = Duration(seconds: 5);

void main() {
  late RpcHttpApp app;
  late RpcHttpServer server;
  late AppEnv env;

  String tokenFor(List<String> permissions) => JWT(
    {
      'sub': 'input-stream-user',
      'permissions': permissions,
    },
    issuer: env.jwtIssuer,
  ).sign(SecretKey(env.jwtSecret), expiresIn: env.jwtLifetime);

  Future<TodoClientRoot> webSocketClient(List<String> permissions) async {
    final transport = await WebSocketRpcTransport.connect(
      Uri.parse('ws://${server.address.address}:${server.port}/rpc/ws'),
      headers: {'authorization': 'Bearer ${tokenFor(permissions)}'},
    );
    addTearDown(transport.close);
    return const TodoModule().createClient(
      transports: RpcClientTransports.duplex(transport),
    );
  }

  setUp(() async {
    final directory = Directory.systemTemp.createTempSync('basic-app-inputs');
    addTearDown(() => directory.deleteSync(recursive: true));
    final database = AppDatabase.atPath('${directory.path}/todos.db');
    addTearDown(database.close);
    env = AppEnv.fromMap({'JWT_SECRET': _secret});
    app = await const TodoModule().buildRpcApp(
      appDatabase: database,
      webSocket: const RpcWebSocketServerOptions(),
      bindings: const RpcContextBindings.empty().withValue(appEnvKey, env),
    );
    addTearDown(app.close);
    server = await app.listen(
      0,
      hostname: InternetAddress.loopbackIPv4.address,
    );
    addTearDown(() => server.close(force: true));
  });

  test('Given a WebSocket client When it streams titles to importMany Then every todo is created and returned', () async {
    final client = await webSocketClient(['tenant.active', 'todo.read']);

    final imported = await client.todo
        .importMany(
          Stream.fromIterable([
            for (final title in ['milk', 'bread', 'eggs'])
              CreateTodoDto(title: title),
          ]),
        )
        .timeout(_deadline);
    final listed = await client.todo.list();

    expect(imported.items.map((todo) => todo.title), ['milk', 'bread', 'eggs']);
    expect(
      listed.items.map((todo) => todo.id),
      imported.items.map((todo) => todo.id),
    );
  });

  test('Given todos When a WebSocket client streams search texts Then each text is answered in order', () async {
    final client = await webSocketClient(['tenant.active', 'todo.read']);
    await client.todo.importMany(
      Stream.fromIterable([
        for (final title in ['buy milk', 'buy bread', 'walk dog'])
          CreateTodoDto(title: title),
      ]),
    );
    final queries = StreamController<SearchTodosDto>();
    final answers = StreamIterator(client.todo.search(queries.stream));

    queries.add(const SearchTodosDto(text: 'buy'));
    expect(await answers.moveNext().timeout(_deadline), isTrue);
    final first = answers.current;
    queries.add(const SearchTodosDto(text: 'dog'));
    expect(await answers.moveNext().timeout(_deadline), isTrue);
    final second = answers.current;
    await queries.close();

    expect(first.items.map((todo) => todo.title), ['buy milk', 'buy bread']);
    expect(second.items.map((todo) => todo.title), ['walk dog']);
    expect(await answers.moveNext().timeout(_deadline), isFalse);
  });

  test('Given an input that fails validation When it is streamed Then the call fails with BAD_REQUEST', () async {
    final client = await webSocketClient(['tenant.active', 'todo.read']);

    await expectLater(
      client.todo.importMany(Stream.value(const CreateTodoDto(title: ''))),
      throwsA(
        isA<RpcException>().having(
          (error) => error.code,
          'code',
          RpcErrorCode.badRequest,
        ),
      ),
    );
    expect((await client.todo.list()).items, isEmpty);
  });

  test('Given a token without the permission When importMany is called Then the guards reject it before any input is read', () async {
    final client = await webSocketClient(['todo.read']);
    var read = false;
    final inputs = StreamController<CreateTodoDto>(onListen: () => read = true);

    await expectLater(
      client.todo.importMany(inputs.stream),
      throwsA(
        isA<RpcException>().having(
          (error) => error.code,
          'code',
          RpcErrorCode.forbidden,
        ),
      ),
    );
    expect(read, isFalse);
  });

  test('Given an in-memory client When it streams to importMany and search Then it answers as WebSocket does', () async {
    final client = const TodoModule().createClient(
      transports: RpcClientTransports.duplex(
        InMemoryRpcTransport(
          app,
          headers: {
            'authorization':
                'Bearer ${tokenFor(['tenant.active', 'todo.read'])}',
          },
        ),
      ),
    );

    await client.todo.importMany(
      Stream.value(const CreateTodoDto(title: 'in memory')),
    );
    final answers = await client.todo
        .search(Stream.value(const SearchTodosDto(text: 'memory')))
        .toList();

    expect(answers.single.items.single.title, 'in memory');
  });

  test('Given only HTTP transports When a streamed-input method is called Then it fails as a configuration error', () {
    final client = const TodoModule().createClient(
      transports: RpcClientTransports.unary(
        HttpRpcTransport(
          baseUrl: 'http://${server.address.address}:${server.port}',
        ),
      ),
    );

    expect(
      () => client.todo.importMany(const Stream.empty()),
      throwsA(isA<RpcClientConfigurationException>()),
    );
  });
}
