import 'dart:async';
import 'dart:io';

import 'package:dart_orpc_client/dart_orpc_client.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:test/test.dart';

const _codec = RpcWebSocketFrameCodec();

void main() {
  group('Given a WebSocket transport with a reconnect policy', () {
    late _Server server;
    late RecordingDelay delay;
    late WebSocketRpcTransport transport;

    Future<void> connect({
      int maxAttempts = 3,
      Duration stableAfter = const Duration(hours: 1),
    }) async {
      delay = RecordingDelay();
      transport = await WebSocketRpcTransport.connect(
        server.uri,
        reconnect: WebSocketReconnectPolicy(
          retry: RetryPolicy(maxAttempts: maxAttempts, jitter: 0),
          stableAfter: stableAfter,
          delay: delay,
        ),
      );
      addTearDown(transport.close);
    }

    Future<void> watch() => transport
        .subscribe(const RpcRequest(method: 'feed.watch'))
        .drain<void>();

    test('When the server accepts and then closes every time then the attempts '
        'run out', () async {
      server = await _Server.start((_, socket, _) {
        unawaited(socket.close(1011, 'Try later.'));
      });
      await connect(maxAttempts: 3);

      await expectLater(
        watch(),
        throwsA(
          _connectionError.having(
            (error) => error.message,
            'message',
            allOf(contains('could not reconnect'), contains('1011: Try later')),
          ),
        ),
      );
      expect(server.connections, 4);
      expect(delay.waits, const [
        Duration(milliseconds: 200),
        Duration(milliseconds: 400),
        Duration(milliseconds: 800),
      ]);
      expect(transport.state, WebSocketConnectionState.closed);
    });

    test('When the server refuses the client with 1008 then it gives up at '
        'once', () async {
      server = await _Server.start((_, socket, _) {
        unawaited(socket.close(1008, 'Not for you.'));
      });
      await connect();

      await expectLater(
        watch(),
        throwsA(
          _connectionError.having(
            (error) => error.message,
            'message',
            contains('1008: Not for you.'),
          ),
        ),
      );
      expect(server.connections, 1);
      expect(transport.state, WebSocketConnectionState.closed);
    });

    test('When a working connection is closed with 1008 then it reconnects and '
        'the attempts start over', () async {
      const rounds = 5;
      server = await _Server.start((connection, socket, frame) {
        final call = frame as RpcWebSocketCallFrame;
        socket.add(_next(call.id, connection));
        if (connection < rounds) {
          unawaited(socket.close(1008, 'Too slow.'));
        } else {
          socket.add(_codec.encode(RpcWebSocketCompleteFrame(call.id)));
        }
      });
      await connect(maxAttempts: 1);

      await watch();

      expect(server.connections, rounds + 1);
      expect(
        delay.waits,
        List.filled(rounds, const Duration(milliseconds: 200)),
      );
    });

    test('When a quiet connection stayed up long enough then the attempts '
        'start over', () async {
      const rounds = 3;
      server = await _Server.start((connection, socket, frame) {
        final call = frame as RpcWebSocketCallFrame;
        if (connection < rounds) {
          unawaited(socket.close());
        } else {
          socket.add(_codec.encode(RpcWebSocketCompleteFrame(call.id)));
        }
      });
      await connect(maxAttempts: 1, stableAfter: Duration.zero);

      await watch();

      expect(server.connections, rounds + 1);
    });

    test('When the connection drops mid-stream then a resumable stream continues after its last cursor', () async {
      server = await _Server.start((connection, socket, frame) {
        final call = frame as RpcWebSocketCallFrame;
        if (connection == 0) {
          socket
            ..add(_next(call.id, 1))
            ..add(_next(call.id, 2));
          unawaited(socket.close());
        } else {
          expect(call.resumeAfter, '2');
          socket
            ..add(_next(call.id, 3))
            ..add(_codec.encode(RpcWebSocketCompleteFrame(call.id)));
        }
      });
      await connect();
      final states = <WebSocketConnectionState>[];
      transport.stateChanges.listen(states.add);

      final events = await transport
          .subscribe(const RpcRequest(method: 'feed.watch'))
          .toList();

      expect(events, [
        {'seq': 1},
        {'seq': 2},
        {'seq': 3},
      ]);
      expect(states, [
        WebSocketConnectionState.reconnecting,
        WebSocketConnectionState.connected,
      ]);
      expect(delay.waits, [const Duration(milliseconds: 200)]);
    });

    test('When the connection drops then a stream that has delivered nothing subscribes again', () async {
      server = await _Server.start((connection, socket, frame) {
        final call = frame as RpcWebSocketCallFrame;
        if (connection == 0) {
          unawaited(socket.close());
        } else {
          expect(call.resumeAfter, isNull);
          socket
            ..add(_codec.encode(RpcWebSocketNextFrame(id: call.id, data: 1)))
            ..add(_codec.encode(RpcWebSocketCompleteFrame(call.id)));
        }
      });
      await connect();

      final events = await transport
          .subscribe(const RpcRequest(method: 'feed.watch'))
          .toList();

      expect(events, [1]);
    });

    test('When the connection drops then a stream without cursors that delivered events fails', () async {
      server = await _Server.start((connection, socket, frame) {
        final call = frame as RpcWebSocketCallFrame;
        socket.add(_codec.encode(RpcWebSocketNextFrame(id: call.id, data: 1)));
        unawaited(socket.close());
      });
      await connect();
      final events = <Object?>[];

      await expectLater(
        transport.subscribe(const RpcRequest(method: 'feed.watch')).map((
          event,
        ) {
          events.add(event);
          return event;
        }).drain<void>(),
        throwsA(_connectionError),
      );
      expect(events, [1]);
    });

    test('When the connection drops then a sent unary call fails and later calls use the new connection', () async {
      server = await _Server.start((connection, socket, frame) {
        final call = frame as RpcWebSocketCallFrame;
        if (connection == 0) {
          unawaited(socket.close());
        } else {
          socket.add(
            _codec.encode(RpcWebSocketResultFrame(id: call.id, data: 'ok')),
          );
        }
      });
      await connect();

      await expectLater(
        transport.send(const RpcRequest(method: 'user.create')),
        throwsA(_connectionError),
      );

      expect(await transport.send(const RpcRequest(method: 'user.get')), 'ok');
      expect(server.connections, 2);
    });

    test('When the server stays down then the transport gives up after the attempts and closes', () async {
      late final _Server down;
      down = await _Server.start((connection, socket, frame) {
        unawaited(socket.close());
        unawaited(down.stop());
      });
      server = down;
      await connect(maxAttempts: 2);

      await expectLater(
        transport
            .subscribe(const RpcRequest(method: 'feed.watch'))
            .drain<void>(),
        throwsA(
          _connectionError.having(
            (error) => error.message,
            'message',
            contains('could not reconnect'),
          ),
        ),
      );
      expect(transport.state, WebSocketConnectionState.closed);
      expect(delay.waits, [
        const Duration(milliseconds: 200),
        const Duration(milliseconds: 400),
      ]);
      await expectLater(
        transport.send(const RpcRequest(method: 'user.get')),
        throwsA(
          isA<RpcClientException>().having(
            (error) => error.kind,
            'kind',
            RpcClientErrorKind.closed,
          ),
        ),
      );
    });

    test('When the app closes the transport while it reconnects then waiting calls fail as closed', () async {
      server = await _Server.start((connection, socket, frame) {
        unawaited(socket.close());
      });
      transport = await WebSocketRpcTransport.connect(
        server.uri,
        reconnect: const WebSocketReconnectPolicy(
          retry: RetryPolicy(initialDelay: Duration(hours: 1)),
        ),
      );
      final reconnecting = transport.stateChanges.firstWhere(
        (state) => state == WebSocketConnectionState.reconnecting,
      );
      final stream = transport
          .subscribe(const RpcRequest(method: 'feed.watch'))
          .drain<void>();
      await reconnecting;
      final waiting = transport.send(const RpcRequest(method: 'user.get'));

      final failures = [
        for (final call in [stream, waiting])
          expectLater(
            call,
            throwsA(
              isA<RpcClientException>().having(
                (error) => error.kind,
                'kind',
                RpcClientErrorKind.closed,
              ),
            ),
          ),
      ];

      await transport.close();

      await Future.wait(failures);
      expect(server.connections, 1);
    });
  });

  test('Given a WebSocket transport without a reconnect policy When the connection drops Then it closes', () async {
    final server = await _Server.start((connection, socket, frame) {
      unawaited(socket.close());
    });
    final transport = await WebSocketRpcTransport.connect(server.uri);
    addTearDown(transport.close);

    await expectLater(
      transport.send(const RpcRequest(method: 'user.get')),
      throwsA(_connectionError),
    );
    expect(transport.state, WebSocketConnectionState.closed);
    expect(server.connections, 1);
  });
}

final _connectionError = isA<RpcClientException>().having(
  (error) => error.kind,
  'kind',
  RpcClientErrorKind.connection,
);

String _next(String id, int seq) => _codec.encode(
  RpcWebSocketNextFrame(id: id, data: {'seq': seq}, cursor: '$seq'),
);

typedef _OnFrame = void Function(
  int connection,
  WebSocket socket,
  RpcWebSocketFrame frame,
);

/// A WebSocket server that hands each client frame to a handler along with
/// the index of the connection it arrived on.
final class _Server {
  _Server._(this._server);

  final HttpServer _server;
  var connections = 0;

  Uri get uri =>
      Uri.parse('ws://${_server.address.address}:${_server.port}/rpc/ws');

  static Future<_Server> start(_OnFrame onFrame) async {
    final server = _Server._(
      await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    );
    addTearDown(server.stop);
    server._server.listen((request) async {
      final socket = await WebSocketTransformer.upgrade(
        request,
        protocolSelector: (_) => rpcWebSocketSubprotocol,
      );
      final connection = server.connections++;
      socket.listen(
        (message) => onFrame(connection, socket, _codec.decode(message)),
      );
    });
    return server;
  }

  Future<void> stop() => _server.close(force: true);
}
