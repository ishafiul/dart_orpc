import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:dart_orpc_websocket/dart_orpc_websocket.dart';
import 'package:test/test.dart';

final class _TodoMissing implements Exception {
  const _TodoMissing();
}

RpcException? _mapError(Object error, StackTrace stackTrace) => switch (error) {
  _TodoMissing() => RpcException.notFound('Todo not found.'),
  _ => null,
};

const _metadata = ProcedureMetadata(
  rpcMethod: 'todo.get',
  controllerNamespace: 'todo',
  methodName: 'get',
  outputTypeCode: 'JsonObject',
);

/// One `mapError` on an app answers a domain exception the same way over
/// every transport.
void main() {
  late RpcHttpServer server;
  late Uri base;
  final reported = <Object>[];

  setUp(() async {
    reported.clear();
    final procedures = RpcProcedureRegistry([
      RpcUnaryProcedure<Null, JsonObject>(
        method: 'todo.get',
        metadata: _metadata,
        decodeInput: (_) => null,
        encodeOutput: (output) => output,
        handler: (_, _) => throw const _TodoMissing(),
      ),
      RpcUnaryProcedure<Null, JsonObject>(
        method: 'todo.broken',
        metadata: _metadata,
        decodeInput: (_) => null,
        encodeOutput: (output) => output,
        handler: (_, _) => throw StateError('secret detail'),
      ),
      RpcStreamProcedure<Null, JsonObject>(
        method: 'todo.watch',
        metadata: _metadata,
        decodeInput: (_) => null,
        encodeOutput: (output) => output,
        handler: (_, _) => Stream.error(const _TodoMissing()),
      ),
    ]);
    final app = RpcHttpApp(
      procedures: procedures,
      restRoutes: RestRouteRegistry([
        RestUnaryRoute(
          method: 'GET',
          path: '/todos/1',
          handler: (_, _, _) => throw const _TodoMissing(),
        ),
        RestStreamRoute(
          path: '/todos/1/events',
          handler: (_, _, _) => Stream.error(const _TodoMissing()),
        ),
      ]),
      serverOptions: RpcHttpServerOptions(
        mapError: _mapError,
        onError: (event) => reported.add(event.error),
      ),
      sseHeartbeatInterval: Duration.zero,
      upgradeHandlers: [RpcWebSocketUpgradeHandler(procedures: procedures)],
    );
    server = await app.listen(
      0,
      hostname: InternetAddress.loopbackIPv4.address,
    );
    base = Uri.parse('http://${server.address.address}:${server.port}');
  });

  tearDown(() => server.close(force: true));

  Future<(int, String)> request(
    String method,
    String path, {
    Object? body,
  }) async {
    final client = HttpClient();
    addTearDown(() => client.close(force: true));
    final request = await client.openUrl(method, base.resolve(path));
    if (body != null) {
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(body));
    }
    final response = await request.close();
    return (response.statusCode, await utf8.decodeStream(response));
  }

  Map<String, Object?> errorOf(String body) =>
      (jsonDecode(body) as Map<String, Object?>)['error']!
          as Map<String, Object?>;

  final isNotFound = isA<RpcException>()
      .having((error) => error.code, 'code', RpcErrorCode.notFound)
      .having((error) => error.message, 'message', 'Todo not found.');

  group('Given an app with an error mapper', () {
    test(
      'When an RPC handler throws a mapped error Then it is NOT_FOUND',
      () async {
        final (status, body) = await request(
          'POST',
          '/rpc',
          body: {'method': 'todo.get'},
        );

        expect(status, HttpStatus.notFound);
        expect(errorOf(body), containsPair('message', 'Todo not found.'));
        expect(reported, [isA<_TodoMissing>()]);
      },
    );

    test(
      'When a REST route throws a mapped error Then it is NOT_FOUND',
      () async {
        final (status, body) = await request('GET', '/todos/1');

        expect(status, HttpStatus.notFound);
        expect(errorOf(body), containsPair('code', 'NOT_FOUND'));
      },
    );

    test('When an SSE stream fails with a mapped error Then the error event is NOT_FOUND', () async {
      final (status, body) = await request('GET', '/todos/1/events');

      expect(status, HttpStatus.ok);
      expect(body, contains('event: dart-orpc-error'));
      expect(body, contains('"code":"NOT_FOUND"'));
      expect(body, contains('Todo not found.'));
    });

    test('When a WebSocket call or stream fails with a mapped error Then it is NOT_FOUND', () async {
      final transport = await WebSocketRpcTransport.connect(
        Uri.parse('ws://${server.address.address}:${server.port}/rpc/ws'),
      );
      addTearDown(transport.close);

      await expectLater(
        transport.send(const RpcRequest(method: 'todo.get')),
        throwsA(isNotFound),
      );
      await expectLater(
        transport.subscribe(const RpcRequest(method: 'todo.watch')).toList(),
        throwsA(isNotFound),
      );
    });

    test(
      'When the mapper returns null Then the client gets INTERNAL_ERROR',
      () async {
        final (status, body) = await request(
          'POST',
          '/rpc',
          body: {'method': 'todo.broken'},
        );

        expect(status, HttpStatus.internalServerError);
        expect(body, isNot(contains('secret detail')));
        expect(reported, [isA<StateError>()]);
      },
    );
  });
}
