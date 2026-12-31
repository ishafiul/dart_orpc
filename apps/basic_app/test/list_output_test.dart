import 'dart:convert';
import 'dart:io';

import 'package:basic_app/database/app_database.dart';
import 'package:basic_app/environment/app_env.dart';
import 'package:basic_app/modules/todo/todo_module.orpc.dart';
import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:dart_orpc/dart_orpc.dart';
import 'package:test/test.dart';

const _secret = 'list-output-secret-of-at-least-32-bytes';

void main() {
  late RpcHttpServer server;
  late String authorization;
  late HttpRpcTransport http;
  late WebSocketRpcTransport socket;

  TodoClientRoot clientOver(RpcUnaryTransport transport) =>
      const TodoModule().createClient(
        transports: RpcClientTransports.unary(transport),
      );

  setUp(() async {
    final directory = Directory.systemTemp.createTempSync('basic-app-list');
    addTearDown(() => directory.deleteSync(recursive: true));
    final database = AppDatabase.atPath('${directory.path}/todos.db');
    addTearDown(database.close);
    final env = AppEnv.fromMap({'JWT_SECRET': _secret});
    final app = await const TodoModule().buildRpcApp(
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
    final token = JWT(
      {
        'sub': 'list-user',
        'permissions': ['todo.read', 'todo.write', 'tenant.active'],
      },
      issuer: env.jwtIssuer,
    ).sign(SecretKey(env.jwtSecret), expiresIn: env.jwtLifetime);
    authorization = 'Bearer $token';
    final host = '${server.address.address}:${server.port}';
    http = HttpRpcTransport(
      baseUrl: 'http://$host',
      headers: {'authorization': authorization},
    );
    addTearDown(http.close);
    socket = await WebSocketRpcTransport.connect(
      Uri.parse('ws://$host/rpc/ws'),
      headers: {'authorization': authorization},
    );
    addTearDown(socket.close);
  });

  Future<Object?> getRecent() async {
    final client = HttpClient();
    addTearDown(() => client.close(force: true));
    final request = await client.getUrl(
      Uri.parse(
        'http://${server.address.address}:${server.port}/todos/recent',
      ),
    );
    request.headers.set(HttpHeaders.authorizationHeader, authorization);
    final response = await request.close();
    expect(response.statusCode, HttpStatus.ok);
    return jsonDecode(await utf8.decodeStream(response));
  }

  test('Given a procedure that returns a list When it is called over RPC, REST and WebSocket Then each gets the same items', () async {
    for (final title in ['first', 'second']) {
      await clientOver(http).todo.create(CreateTodoDto(title: title));
    }

    final overHttp = await clientOver(http).todo.recent();
    final overSocket = await clientOver(socket).todo.recent();

    expect(overHttp.map((todo) => todo.title), ['second', 'first']);
    expect(overSocket, overHttp);
    expect(await getRecent(), [
      for (final todo in overHttp) jsonDecode(jsonEncode(todo)),
    ]);
  });

  test('Given a procedure that returns a list When there is nothing Then the list is empty', () async {
    expect(await clientOver(http).todo.recent(), isEmpty);
    expect(await getRecent(), isEmpty);
  });
}
