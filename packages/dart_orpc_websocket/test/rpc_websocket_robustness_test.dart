import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:dart_orpc_websocket/dart_orpc_websocket.dart';
import 'package:test/test.dart';

/// What one client can do to a server that others use too: every error must
/// stay inside its call or connection. An uncaught one fails these tests, as
/// it would stop a server.
void main() {
  group('Given a client that sends a malformed frame', () {
    for (final (name, text) in [
      ('type', jsonEncode({'type': 'x' * 500})),
      ('non-ASCII type', jsonEncode({'type': 'é' * 500})),
      ('kind', jsonEncode({'type': 'call', 'id': '1', 'kind': 'x' * 500})),
    ]) {
      test('When its $name is too long for a close reason Then only its '
          'connection closes', () async {
        final server = await _Server.start();
        final socket = await server.connect();
        final closed = socket.listen((_) {}).asFuture<void>();

        socket.add(text);
        await closed.timeout(const Duration(seconds: 2));

        expect(socket.closeCode, WebSocketStatus.protocolError);
        expect(socket.closeReason, isNotEmpty);
        expect(utf8.encode(socket.closeReason!).length, lessThan(124));
        await pumpEventQueue();
        expect(server.handler.activeConnections, 0);
        expect(server.errors, isEmpty);
      });
    }
  });
}

final class _Server {
  _Server._(this._server, this.handler, this.errors);

  final RpcHttpServer _server;
  final RpcWebSocketUpgradeHandler handler;

  /// What `onError` got.
  final List<Object> errors;

  static Future<_Server> start({
    List<RegisteredRpcProcedure> procedures = const [],
    RpcWebSocketServerOptions options = const RpcWebSocketServerOptions(),
  }) async {
    final registry = RpcProcedureRegistry(procedures);
    final errors = <Object>[];
    final handler = RpcWebSocketUpgradeHandler(
      procedures: registry,
      options: options,
    );
    final server = await RpcHttpApp(
      procedures: registry,
      serverOptions: RpcHttpServerOptions(
        onError: (event) => errors.add(event.error),
      ),
      upgradeHandlers: [handler],
    ).listen(0, hostname: InternetAddress.loopbackIPv4.address);
    addTearDown(() => server.close(force: true));
    return _Server._(server, handler, errors);
  }

  Future<WebSocket> connect() async {
    final socket = await WebSocket.connect(
      'ws://${_server.address.address}:${_server.port}/rpc/ws',
      protocols: const [rpcWebSocketSubprotocol],
    );
    addTearDown(socket.close);
    return socket;
  }
}
