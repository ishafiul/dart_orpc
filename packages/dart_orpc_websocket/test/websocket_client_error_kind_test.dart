import 'dart:io';

import 'package:dart_orpc_client/dart_orpc_client.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:dart_orpc_websocket/dart_orpc_websocket.dart';
import 'package:test/test.dart';

Matcher _clientError(RpcClientErrorKind kind) => throwsA(
  isA<RpcClientException>().having((error) => error.kind, 'kind', kind),
);

void main() {
  test('Given no server When connecting Then the kind is connection', () async {
    final unused = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = unused.port;
    await unused.close();

    await expectLater(
      WebSocketRpcTransport.connect(Uri.parse('ws://127.0.0.1:$port/rpc/ws')),
      _clientError(RpcClientErrorKind.connection),
    );
  });

  test(
    'Given a closed transport When calling Then the kind is closed',
    () async {
      final procedures = RpcProcedureRegistry(const []);
      final server = await RpcHttpApp(
        procedures: procedures,
        upgradeHandlers: [RpcWebSocketUpgradeHandler(procedures: procedures)],
      ).listen(0, hostname: InternetAddress.loopbackIPv4.address);
      addTearDown(() => server.close(force: true));
      final transport = await WebSocketRpcTransport.connect(
        Uri.parse('ws://127.0.0.1:${server.port}/rpc/ws'),
      );

      await transport.close();

      await expectLater(
        transport.send(const RpcRequest(method: 'todo.list')),
        _clientError(RpcClientErrorKind.closed),
      );
      await expectLater(
        transport.subscribe(const RpcRequest(method: 'todo.watch')).toList(),
        _clientError(RpcClientErrorKind.closed),
      );
    },
  );

  test('Given an open transport When the request is not JSON Then the kind is encoding', () async {
    final procedures = RpcProcedureRegistry(const []);
    final server = await RpcHttpApp(
      procedures: procedures,
      upgradeHandlers: [RpcWebSocketUpgradeHandler(procedures: procedures)],
    ).listen(0, hostname: InternetAddress.loopbackIPv4.address);
    addTearDown(() => server.close(force: true));
    final transport = await WebSocketRpcTransport.connect(
      Uri.parse('ws://127.0.0.1:${server.port}/rpc/ws'),
    );
    addTearDown(transport.close);
    final notJson = RpcRequest(method: 'todo.add', input: Object());

    await expectLater(
      transport.send(notJson),
      _clientError(RpcClientErrorKind.encoding),
    );
    await expectLater(
      transport.subscribe(notJson).toList(),
      _clientError(RpcClientErrorKind.encoding),
    );
  });
}
