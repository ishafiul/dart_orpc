import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:basic_app/database/app_database.dart';
import 'package:basic_app/environment/app_env.dart';
import 'package:basic_app/modules/todo/todo_module.orpc.dart';
import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:dart_orpc/dart_orpc.dart';
import 'package:dart_orpc/testing.dart';
import 'package:test/test.dart';

const _secret = 'resumable-secret-of-at-least-32-bytes';
const _liveEvents = '/todos/live-events';
const _deadline = Duration(seconds: 5);
const _probeWindow = Duration(milliseconds: 100);

void main() {
  late RpcHttpApp app;
  late RpcHttpServer server;
  late String token;
  late TodoClientRoot local;

  Uri uri(String scheme, String path) =>
      Uri.parse('$scheme://${server.address.address}:${server.port}$path');

  setUp(() async {
    final directory = Directory.systemTemp.createTempSync('basic-app-resume');
    addTearDown(() => directory.deleteSync(recursive: true));
    final database = AppDatabase.atPath('${directory.path}/todos.db');
    addTearDown(database.close);
    final env = AppEnv.fromMap({'JWT_SECRET': _secret});
    token = JWT(
      {
        'sub': 'resume-user',
        'permissions': ['todo.read', 'todo.write', 'tenant.active'],
      },
      issuer: env.jwtIssuer,
    ).sign(SecretKey(env.jwtSecret), expiresIn: env.jwtLifetime);
    app = await const TodoModule().buildRpcApp(
      appDatabase: database,
      webSocket: const RpcWebSocketServerOptions(),
      sseHeartbeatInterval: Duration.zero,
      bindings: const RpcContextBindings.empty().withValue(appEnvKey, env),
    );
    addTearDown(app.close);
    server = await app.listen(
      0,
      hostname: InternetAddress.loopbackIPv4.address,
    );
    addTearDown(() => server.close(force: true));
    local = const TodoModule().createClient(
      transports: RpcClientTransports.duplex(
        InMemoryRpcTransport(app, headers: {'authorization': 'Bearer $token'}),
      ),
    );
    for (final title in ['first', 'second', 'third']) {
      await local.todo.create(CreateTodoDto(title: title));
    }
  });

  Future<HttpClientResponse> getSse(String lastEventId) async {
    final client = HttpClient();
    addTearDown(() => client.close(force: true));
    final request = await client.getUrl(uri('http', _liveEvents));
    request.headers
      ..set(HttpHeaders.authorizationHeader, 'Bearer $token')
      ..set('last-event-id', lastEventId);
    return request.close();
  }

  test('Given todo changes When an SSE client reconnects with Last-Event-ID Then it gets the changes it missed with their ids', () async {
    final response = await getSse('1');
    final lines = await response
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .where((line) => line.isNotEmpty)
        .take(4)
        .toList()
        .timeout(_deadline);

    expect(response.statusCode, HttpStatus.ok);
    expect(lines[0], 'id: 2');
    expect(lines[1], contains('"sequence":2'));
    expect(lines[2], 'id: 3');
    expect(lines[3], contains('"title":"third"'));
  });

  test('Given todo changes When the Last-Event-ID is not a known sequence Then the request fails with BAD_REQUEST', () async {
    final response = await getSse('99');
    final body = await response.transform(utf8.decoder).join();

    expect(response.statusCode, HttpStatus.badRequest);
    expect(body, contains('"code":"BAD_REQUEST"'));
  });

  Future<void> expectResume(
    RpcStreamTransport transport,
    Future<void> Function() cutNetwork,
  ) async {
    final client = const TodoModule().createClient(
      transports: RpcClientTransports.streaming(transport),
    );
    final changes = <TodoChangeResponseDto>[];
    var arrival = Completer<void>();
    final subscription = client.todo.watchLive().listen((change) {
      changes.add(change);
      arrival.complete();
      arrival = Completer();
    });
    addTearDown(subscription.cancel);
    Future<TodoChangeResponseDto> next(int count) async {
      while (changes.length < count) {
        await arrival.future.timeout(_deadline);
      }
      return changes[count - 1];
    }

    for (
      var probeUntilSubscribed = 0;
      changes.isEmpty;
      probeUntilSubscribed++
    ) {
      expect(
        probeUntilSubscribed,
        lessThan(50),
        reason: 'The live stream never started.',
      );
      await local.todo.create(
        CreateTodoDto(title: 'probe $probeUntilSubscribed'),
      );
      await arrival.future.timeout(_probeWindow, onTimeout: () {});
    }
    final first = changes.first.sequence;

    await cutNetwork();
    await local.todo.create(const CreateTodoDto(title: 'while down'));

    final missed = await next(2);
    expect(missed.sequence, first + 1);
    expect(missed.todo.title, 'while down');
    await local.todo.create(const CreateTodoDto(title: 'after restart'));
    expect((await next(3)).sequence, first + 2);
  }

  test('Given a WebSocket client with a reconnect policy When the network drops mid-stream Then the generated client resumes after the last change', () async {
    final proxy = await _NetworkCuttingProxy.start(server.port);
    final transport = await WebSocketRpcTransport.connect(
      Uri.parse('ws://${proxy.address}:${proxy.port}/rpc/ws'),
      headers: {'authorization': 'Bearer $token'},
      reconnect: const WebSocketReconnectPolicy(
        retry: RetryPolicy(
          maxAttempts: 20,
          initialDelay: Duration(milliseconds: 50),
        ),
      ),
    );
    addTearDown(transport.close);
    await expectResume(transport, () async {
      final reconnecting = transport.stateChanges.firstWhere(
        (state) => state == WebSocketConnectionState.reconnecting,
      );
      proxy.dropConnections();
      await reconnecting.timeout(_deadline);
    });
  });

  test('Given an HTTP client with a reconnect policy When the network drops mid-stream Then the generated client resumes after the last change', () async {
    final proxy = await _NetworkCuttingProxy.start(server.port);
    final transport = HttpRpcTransport(
      baseUrl: 'http://${proxy.address}:${proxy.port}',
      headers: {'authorization': 'Bearer $token'},
      streamReconnect: const HttpStreamReconnectPolicy(
        retry: RetryPolicy(
          maxAttempts: 20,
          initialDelay: Duration(milliseconds: 50),
        ),
      ),
    );
    addTearDown(transport.close);
    await expectResume(transport, () async => proxy.dropConnections());
  });
}

final class _NetworkCuttingProxy {
  _NetworkCuttingProxy._(this._server, this._target);

  final ServerSocket _server;
  final int _target;
  final List<Socket> _sockets = [];

  String get address => _server.address.address;

  int get port => _server.port;

  static Future<_NetworkCuttingProxy> start(int target) async {
    final proxy = _NetworkCuttingProxy._(
      await ServerSocket.bind(InternetAddress.loopbackIPv4, 0),
      target,
    );
    addTearDown(proxy._close);
    proxy._server.listen(proxy._forward);
    return proxy;
  }

  Future<void> _forward(Socket client) async {
    final upstream = await Socket.connect(
      InternetAddress.loopbackIPv4,
      _target,
    );
    _sockets.addAll([client, upstream]);
    client.listen(upstream.add, onDone: upstream.destroy, onError: (_) {});
    upstream.listen(client.add, onDone: client.destroy, onError: (_) {});
  }

  void dropConnections() {
    for (final socket in _sockets) {
      socket.destroy();
    }
    _sockets.clear();
  }

  Future<void> _close() async {
    dropConnections();
    await _server.close();
  }
}
