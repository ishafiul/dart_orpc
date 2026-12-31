import 'dart:async';
import 'dart:io';

import 'package:dart_orpc_client/dart_orpc_client.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:test/test.dart';

const _codec = RpcWebSocketFrameCodec();
const _short = Duration(milliseconds: 100);

final _connectionError = isA<RpcClientException>().having(
  (error) => error.kind,
  'kind',
  RpcClientErrorKind.connection,
);

void main() {
  group('Given a server that accepts TCP and never answers', () {
    late ServerSocket server;
    late Completer<void> dropped;
    late Uri uri;

    setUp(() async {
      dropped = Completer();
      server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((socket) {
        socket.listen(
          null,
          onError: (_) {},
          onDone: () {
            socket.destroy();
            dropped.complete();
          },
        );
      });
      addTearDown(server.close);
      uri = Uri.parse('ws://127.0.0.1:${server.port}/rpc/ws');
    });

    test('When a client connects Then it fails after the timeout and drops '
        'the connection', () async {
      final watch = Stopwatch()..start();

      await expectLater(
        WebSocketRpcTransport.connect(uri, connectTimeout: _short),
        throwsA(
          _connectionError.having(
            (error) => error.message,
            'message',
            contains('no answer within 100 ms'),
          ),
        ),
      );

      expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
      await dropped.future.timeout(const Duration(seconds: 5));
    });
  });

  group('Given a connection that dies silently', () {
    late int connections;
    late Uri uri;

    setUp(() async {
      connections = 0;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((request) async {
        final socket = await WebSocketTransformer.upgrade(
          request,
          protocolSelector: (protocols) => protocols.first,
        );
        socket.listen((message) {
          final call = _codec.decode(message) as RpcWebSocketCallFrame;
          socket
            ..add(_codec.encode(RpcWebSocketNextFrame(id: call.id, data: 1)))
            ..add(_codec.encode(RpcWebSocketCompleteFrame(call.id)));
        });
      });
      final network = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(network.close);
      network.listen((client) async {
        connections++;
        if (connections == 1) return _forwardUpgradeOnly(client, server.port);
        final socket = await Socket.connect(
          InternetAddress.loopbackIPv4,
          server.port,
        );
        unawaited(client.cast<List<int>>().pipe(socket).catchError((_) {}));
        unawaited(socket.cast<List<int>>().pipe(client).catchError((_) {}));
      });
      uri = Uri.parse('ws://127.0.0.1:${network.port}/rpc/ws');
    });

    test('When no ping is answered Then calls fail', () async {
      final transport = await WebSocketRpcTransport.connect(
        uri,
        pingInterval: _short,
      );
      addTearDown(transport.close);

      await expectLater(
        transport.send(const RpcRequest(method: 'todo.get')),
        throwsA(_connectionError),
      );
      expect(transport.state, WebSocketConnectionState.closed);
    });

    test('When it may reconnect Then a quiet stream moves to a new '
        'connection', () async {
      final transport = await WebSocketRpcTransport.connect(
        uri,
        pingInterval: _short,
        reconnect: WebSocketReconnectPolicy(delay: RecordingDelay()),
      );
      addTearDown(transport.close);

      final events = await transport
          .subscribe(const RpcRequest(method: 'feed.watch'))
          .toList();

      expect(events, [1]);
      expect(connections, 2);
    });
  });
}

/// Passes [client]'s upgrade to [port] and the answer back, then drops all
/// that either side sends: no pong and no answer, as when the network between
/// the two is gone.
Future<void> _forwardUpgradeOnly(Socket client, int port) async {
  final server = await Socket.connect(InternetAddress.loopbackIPv4, port);
  void forwardFirst(Socket from, Socket to) {
    var isFirst = true;
    from.listen(
      (bytes) {
        if (isFirst) to.add(bytes);
        isFirst = false;
      },
      onError: (_) {},
      onDone: to.destroy,
    );
  }

  forwardFirst(client, server);
  forwardFirst(server, client);
}
