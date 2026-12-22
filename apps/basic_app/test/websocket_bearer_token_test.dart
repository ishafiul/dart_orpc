import 'dart:io';

import 'package:basic_app/database/app_database.dart';
import 'package:basic_app/environment/app_env.dart';
import 'package:basic_app/modules/todo/todo_module.orpc.dart';
import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:dart_orpc/dart_orpc.dart';
import 'package:test/test.dart';

const _secret = 'web-socket-token-secret-of-at-least-32-bytes';

void main() {
  late AppEnv env;
  late Uri uri;

  String tokenFor(List<String> permissions, {Duration? expiresIn}) =>
      JWT(
        {'sub': 'web-user', 'permissions': permissions},
        issuer: env.jwtIssuer,
      ).sign(
        SecretKey(env.jwtSecret),
        expiresIn: expiresIn ?? env.jwtLifetime,
      );

  Future<(TodoClientRoot, WebSocketRpcTransport)> clientWith(
    RpcBearerTokenProvider provider,
  ) async {
    final transport = await WebSocketRpcTransport.connect(
      uri,
      bearerTokenProvider: provider,
    );
    addTearDown(transport.close);
    return (
      const TodoModule().createClient(
        transports: RpcClientTransports.duplex(transport),
      ),
      transport,
    );
  }

  setUp(() async {
    final directory = Directory.systemTemp.createTempSync('basic-app-ws');
    addTearDown(() => directory.deleteSync(recursive: true));
    final database = AppDatabase.atPath('${directory.path}/todos.db');
    addTearDown(database.close);
    env = AppEnv.fromMap({'JWT_SECRET': _secret});
    final app = await const TodoModule().buildRpcApp(
      appDatabase: database,
      webSocket: const RpcWebSocketServerOptions(acceptBearerTokens: true),
      bindings: const RpcContextBindings.empty().withValue(appEnvKey, env),
    );
    addTearDown(app.close);
    final server = await app.listen(
      0,
      hostname: InternetAddress.loopbackIPv4.address,
    );
    addTearDown(() => server.close(force: true));
    uri = Uri.parse('ws://${server.address.address}:${server.port}/rpc/ws');
  });

  Matcher failsWith(RpcErrorCode code) => throwsA(
    isA<RpcException>().having((error) => error.code, 'code', code),
  );

  group('Given a WebSocket client that sends no headers, as a browser', () {
    test('When it provides a valid token Then the JWT guard passes', () async {
      final (client, _) = await clientWith(
        () => tokenFor(['todo.read', 'tenant.active']),
      );

      await client.todo.create(const CreateTodoDto(title: 'From the web'));

      expect((await client.todo.list()).items.single.title, 'From the web');
    });

    test('When it has no token Then guarded calls are refused', () async {
      final (client, _) = await clientWith(() => null);

      await expectLater(
        client.todo.list(),
        failsWith(RpcErrorCode.unauthorized),
      );
    });

    test('When its token expired Then a refresh lets it call again', () async {
      final tokens = [
        tokenFor(['todo.read'], expiresIn: const Duration(hours: -1)),
        tokenFor(['todo.read']),
      ].iterator;
      final (client, transport) = await clientWith(
        () => (tokens..moveNext()).current,
      );

      await expectLater(
        client.todo.list(),
        failsWith(RpcErrorCode.unauthorized),
      );
      await transport.refreshBearerToken();

      expect((await client.todo.list()).items, isEmpty);
    });
  });
}
