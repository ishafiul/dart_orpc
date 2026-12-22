import 'dart:async';
import 'dart:io';

import 'package:dart_orpc_client/dart_orpc_client.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:test/test.dart';

const _codec = RpcWebSocketFrameCodec();
const _ping = RpcRequest(method: 'app.ping');

void main() {
  late _Server server;

  setUp(() async => server = await _Server.start());

  Future<WebSocketRpcTransport> connect(
    RpcBearerTokenProvider? provider, {
    int maxAttempts = 3,
  }) async {
    final transport = await WebSocketRpcTransport.connect(
      server.uri,
      bearerTokenProvider: provider,
      reconnect: WebSocketReconnectPolicy(
        retry: RetryPolicy(maxAttempts: maxAttempts, jitter: 0),
        delay: RecordingDelay(),
      ),
    );
    addTearDown(transport.close);
    return transport;
  }

  group('Given a transport with a bearer token provider', () {
    test('When it connects Then the token goes before any call', () async {
      final transport = await connect(() async => 'one');
      await transport.send(_ping);

      expect(server.log, ['0:auth one', '0:call']);
      expect(server.requestedUris.single.query, isEmpty);
    });

    test('When it reconnects Then a new token goes before the calls', () async {
      final tokens = ['one', 'two'].iterator;
      final transport = await connect(() => (tokens..moveNext()).current);

      await server.dropConnections();
      await transport.stateChanges.firstWhere(
        (state) => state == WebSocketConnectionState.connected,
      );
      await transport.send(_ping);

      expect(server.log, ['0:auth one', '1:auth two', '1:call']);
    });

    test(
      'When the provider fails on reconnect Then it is asked again',
      () async {
        var asked = 0;
        final transport = await connect(
          () => ++asked == 2 ? throw StateError('offline') : 'token$asked',
        );

        await server.dropConnections();
        await transport.stateChanges.firstWhere(
          (state) => state == WebSocketConnectionState.connected,
        );
        await transport.send(_ping);

        expect(server.log, ['0:auth token1', '1:auth token3', '1:call']);
      },
    );

    test('When the token is refreshed Then later calls follow it', () async {
      final tokens = <String?>['one', 'two', null].iterator;
      final transport = await connect(() => (tokens..moveNext()).current);

      await transport.send(_ping);
      await transport.refreshBearerToken();
      await transport.send(_ping);
      await transport.refreshBearerToken();
      await transport.send(_ping);

      expect(server.log, [
        '0:auth one',
        '0:call',
        '0:auth two',
        '0:call',
        '0:auth null',
        '0:call',
      ]);
    });

    test('When refreshes overlap Then the last one started wins', () async {
      final slow = Completer<String>();
      final answers = <FutureOr<String?>>['one', slow.future, 'three'];
      final transport = await connect(() => answers.removeAt(0));

      final first = transport.refreshBearerToken();
      await transport.refreshBearerToken();
      slow.complete('two');
      await first;
      await transport.send(_ping);

      expect(server.log, ['0:auth one', '0:auth three', '0:call']);
    });

    test('When it is refreshed while reconnecting Then the new connection '
        'gets the newest token', () async {
      final reconnecting = Completer<String>();
      final answers = <FutureOr<String?>>[
        'one',
        reconnecting.future,
        'refreshed',
        'refreshed',
      ];
      final transport = await connect(() => answers.removeAt(0));

      await server.dropConnections();
      await _until(() => answers.length == 2);
      await transport.refreshBearerToken();
      reconnecting.complete('stale');
      await transport.send(_ping);

      expect(server.log, ['0:auth one', '1:auth refreshed', '1:call']);
    });

    test('When the provider has no token Then none is sent', () async {
      final transport = await connect(() => null);
      await transport.send(_ping);

      expect(server.log, ['0:call']);
    });
  });

  test(
    'Given no provider When the token is refreshed Then it throws',
    () async {
      final transport = await connect(null);

      expect(transport.refreshBearerToken(), throwsStateError);
    },
  );
}

Future<void> _until(bool Function() condition) async {
  while (!condition()) {
    await Future<void>.delayed(const Duration(milliseconds: 1));
  }
}

/// Answers every call, and logs each frame with its connection's index.
final class _Server {
  _Server._(this._server);

  final HttpServer _server;
  final log = <String>[];
  final requestedUris = <Uri>[];
  final _sockets = <WebSocket>[];

  Uri get uri =>
      Uri.parse('ws://${_server.address.address}:${_server.port}/rpc/ws');

  static Future<_Server> start() async {
    final server = _Server._(
      await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    );
    addTearDown(() => server._server.close(force: true));
    server._server.listen(server._accept);
    return server;
  }

  Future<void> _accept(HttpRequest request) async {
    requestedUris.add(request.uri);
    final socket = await WebSocketTransformer.upgrade(
      request,
      protocolSelector: (_) => rpcWebSocketSubprotocol,
    );
    final connection = _sockets.length;
    _sockets.add(socket);
    socket.listen((message) {
      switch (_codec.decode(message)) {
        case RpcWebSocketAuthFrame(:final bearerToken):
          log.add('$connection:auth $bearerToken');
        case RpcWebSocketCallFrame(:final id):
          log.add('$connection:call');
          socket.add(_codec.encode(RpcWebSocketResultFrame(id: id)));
        default:
      }
    });
  }

  Future<void> dropConnections() =>
      Future.wait([for (final socket in _sockets) socket.close()]);
}
