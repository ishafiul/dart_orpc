import 'dart:convert';
import 'dart:io';

import 'package:basic_app/database/app_database.dart';
import 'package:basic_app/environment/app_env.dart';
import 'package:basic_app/modules/auth/auth_module.orpc.dart';
import 'package:dart_orpc/dart_orpc.dart';
import 'package:test/test.dart';

const _login = {'email': 'nobody@example.com', 'password': 'passw0rd1'};
const _attempts = 10;

void main() {
  late RpcHttpServer server;

  setUp(() async {
    final directory = Directory.systemTemp.createTempSync('basic-app-limit');
    addTearDown(() => directory.deleteSync(recursive: true));
    final database = AppDatabase.atPath('${directory.path}/todos.db');
    addTearDown(database.close);
    final app = await const AuthModule().buildRpcApp(
      appDatabase: database,
      webSocket: const RpcWebSocketServerOptions(),
      serverOptions: const RpcHttpServerOptions(maxRpcBatchSize: 20),
      bindings: const RpcContextBindings.empty().withValue(
        appEnvKey,
        AppEnv.fromMap({
          'JWT_SECRET': 'rate-limit-secret-of-at-least-32-bytes',
        }),
      ),
    );
    addTearDown(app.close);
    server = await app.listen(
      0,
      hostname: InternetAddress.loopbackIPv4.address,
    );
    addTearDown(() => server.close(force: true));
  });

  Future<HttpClientResponse> post(String path, Object? body) async {
    final client = HttpClient();
    addTearDown(() => client.close(force: true));
    final request = await client.postUrl(
      Uri.parse('http://${server.address.address}:${server.port}$path'),
    );
    request.headers.contentType = ContentType.json;
    request.write(jsonEncode(body));
    return request.close();
  }

  Future<WebSocketRpcTransport> connect() async {
    final transport = await WebSocketRpcTransport.connect(
      Uri.parse('ws://${server.address.address}:${server.port}/rpc/ws'),
    );
    addTearDown(transport.close);
    return transport;
  }

  Matcher failsWith(RpcErrorCode code) => throwsA(
    isA<RpcException>().having((error) => error.code, 'code', code),
  );

  test('Given the login limit When a client spreads its attempts over RPC, a batch, REST and WebSocket Then they share one count', () async {
    const call = {'method': 'auth.login', 'input': _login};
    final socket = await connect();
    const request = RpcRequest(method: 'auth.login', input: _login);

    expect((await post('/rpc', call)).statusCode, HttpStatus.unauthorized);
    expect(
      (await post('/auth/login', _login)).statusCode,
      HttpStatus.unauthorized,
    );
    await expectLater(
      socket.send(request),
      failsWith(RpcErrorCode.unauthorized),
    );
    final batch = await post('/rpc', [
      for (var index = 3; index < _attempts + 1; index++) call,
    ]);
    final codes = [
      for (final answer
          in jsonDecode(await utf8.decodeStream(batch)) as List<Object?>)
        ((answer! as JsonObject)['error']! as JsonObject)['code'],
    ];
    expect(codes, [
      for (var index = 3; index < _attempts; index++) 'UNAUTHORIZED',
      'RESOURCE_EXHAUSTED',
    ]);

    await expectLater(
      socket.send(request),
      failsWith(RpcErrorCode.resourceExhausted),
    );
    final refused = await post('/auth/login', _login);
    expect(refused.statusCode, HttpStatus.tooManyRequests);
    expect(
      int.parse(refused.headers.value('retry-after')!),
      inInclusiveRange(1, 60),
    );
  });

  test('Given the login limit is used up When the client signs up Then other procedures still answer', () async {
    for (var index = 0; index < _attempts; index++) {
      await post('/auth/login', _login);
    }

    final response = await post('/auth/signup', {'name': 'Ada', ..._login});

    expect(response.statusCode, HttpStatus.ok);
  });
}
