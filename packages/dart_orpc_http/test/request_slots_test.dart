import 'dart:async';
import 'dart:io';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:test/test.dart';

/// Which requests hold a slot of `maxConcurrentRequests`, and for how long.
void main() {
  late RpcHttpServer server;
  late HttpClient client;
  late Completer<void> release;
  late int running;
  late int checks;

  setUp(() {
    release = Completer();
    running = 0;
    checks = 0;
    client = HttpClient();
  });

  tearDown(() async {
    if (!release.isCompleted) release.complete();
    client.close(force: true);
    await server.close(force: true);
  });

  Future<void> start({
    int maxConcurrentRequests = 2,
    int? maxConcurrentStreams,
    Duration? handlerTimeout,
    FutureOr<bool> Function()? check,
  }) async {
    final procedures = RpcProcedureRegistry([
      RpcProcedure<Object?, Object?>(
        method: 'work.run',
        metadata: _metadata('work.run', RpcProcedureKind.unary),
        decodeInput: (raw) => raw,
        encodeOutput: (value) => value,
        // It does not look at its cancellation.
        handler: (_, _) async {
          running++;
          await release.future;
          running--;
          return 1;
        },
      ),
    ]);
    server = await RpcHttpApp(
      procedures: procedures,
      restRoutes: RestRouteRegistry([
        RestStreamRoute(
          path: '/events',
          // The head goes out with the first event.
          handler: (_, _, _) => (StreamController<int>()..add(1)).stream,
        ),
        RestUnaryRoute(
          method: 'GET',
          path: '/quick',
          handler: (_, _, _) => 'ok',
        ),
      ]),
      health: RpcHttpHealthOptions(
        path: '/health',
        livenessPath: '/live',
        readinessPath: '/ready',
        check: check,
      ),
      maxConcurrentRequests: maxConcurrentRequests,
      serverOptions: RpcHttpServerOptions(
        maxConcurrentStreams: maxConcurrentStreams,
        handlerTimeout: handlerTimeout,
      ),
    ).listen(0, hostname: InternetAddress.loopbackIPv4.address);
  }

  Uri uri(String path) => Uri.parse('http://127.0.0.1:${server.port}$path');

  Future<int> status(String path) async {
    final response = await (await client.getUrl(uri(path))).close();
    await response.drain<void>();
    return response.statusCode;
  }

  Future<HttpClientResponse> openStream() async =>
      (await client.getUrl(uri('/events'))).close();

  Future<Socket> callWork() async {
    final socket = await Socket.connect('127.0.0.1', server.port);
    addTearDown(socket.destroy);
    socket
      ..write('POST /rpc/work.run HTTP/1.1\r\nHost: localhost\r\n')
      ..write('Content-Type: application/json\r\nContent-Length: 2\r\n\r\n{}');
    await socket.flush();
    return socket;
  }

  Future<void> until(FutureOr<bool> Function() condition) async {
    final end = DateTime.now().add(const Duration(seconds: 5));
    while (!await condition()) {
      if (DateTime.now().isAfter(end)) fail('It did not happen in time.');
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  test('When clients call and disconnect in a loop Then no more handlers run '
      'than the limit', () async {
    await start();

    for (var i = 0; i < 10; i++) {
      final socket = await callWork();
      if (i < 2) await until(() => running == i + 1);
      socket.destroy();
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }

    expect(running, 2);
    expect(await status('/quick'), HttpStatus.serviceUnavailable);

    release.complete();
    await until(() async => await status('/quick') == HttpStatus.ok);
  });

  test('When a handler passes its deadline Then it keeps its slot', () async {
    await start(
      maxConcurrentRequests: 1,
      handlerTimeout: const Duration(milliseconds: 50),
    );

    final socket = await callWork();
    final answer = String.fromCharCodes(await socket.first);
    expect(answer, startsWith('HTTP/1.1 5'));
    expect(await status('/quick'), HttpStatus.serviceUnavailable);

    release.complete();
    await until(() async => await status('/quick') == HttpStatus.ok);
  });

  test('When streams stay open Then other requests are still served', () async {
    await start();

    final open = [for (var i = 0; i < 5; i++) await openStream()];

    expect(open.map((response) => response.statusCode), everyElement(200));
    expect(await status('/quick'), HttpStatus.ok);
  });

  test('When too many streams are open Then the next gets 503 until one '
      'closes', () async {
    await start(maxConcurrentStreams: 2);
    final first = await openStream();
    await openStream();

    final refused = await openStream();
    expect(refused.statusCode, HttpStatus.serviceUnavailable);
    await refused.drain<void>();
    expect(await status('/quick'), HttpStatus.ok);

    await first.listen(null).cancel();
    await until(() async {
      final next = await openStream();
      if (next.statusCode == HttpStatus.ok) return true;
      await next.drain<void>();
      return false;
    });
  });

  test('When every slot is taken Then health checks still answer', () async {
    await start(maxConcurrentRequests: 1);
    await callWork();
    await until(() => running == 1);

    expect(await status('/quick'), HttpStatus.serviceUnavailable);
    for (final path in ['/health', '/live', '/ready']) {
      expect(await status(path), HttpStatus.ok, reason: path);
      final head = await (await client.headUrl(uri(path))).close();
      expect(head.statusCode, HttpStatus.ok, reason: 'HEAD $path');
    }
  });

  test('When health requests flood a slow check Then they share it', () async {
    final checked = Completer<bool>();
    await start(
      check: () {
        checks++;
        return checked.future;
      },
    );

    final answers = [for (var i = 0; i < 20; i++) status('/health')];
    await until(() => checks > 0);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    checked.complete(true);

    expect(await Future.wait(answers), everyElement(HttpStatus.ok));
    expect(checks, 1);
    expect(await status('/health'), HttpStatus.ok);
    expect(checks, 2, reason: 'a later request checks again');
  });
}

ProcedureMetadata _metadata(String method, RpcProcedureKind kind) =>
    ProcedureMetadata(
      rpcMethod: method,
      controllerNamespace: method.split('.').first,
      methodName: method.split('.').last,
      outputTypeCode: 'Object?',
      kind: kind,
    );
