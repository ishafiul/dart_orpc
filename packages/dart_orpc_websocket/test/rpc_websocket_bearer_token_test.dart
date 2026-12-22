import 'dart:async';
import 'dart:io';

import 'package:dart_orpc_client/dart_orpc_client.dart'
    show RpcBearerTokenProvider;
import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:dart_orpc_websocket/dart_orpc_websocket.dart';
import 'package:test/test.dart';

const _whoAmI = RpcRequest(method: 'app.whoAmI');
const _deadline = Duration(seconds: 5);

void main() {
  late Uri uri;
  late Completer<void> release;

  Future<void> serve(RpcWebSocketServerOptions options) async {
    release = Completer();
    final procedures = RpcProcedureRegistry([
      _procedure('whoAmI', (context) => context.headerValue('authorization')),
      _procedure('slow', (context) async {
        await release.future;
        return context.headerValue('authorization');
      }),
    ]);
    final server = await RpcHttpApp(
      procedures: procedures,
      upgradeHandlers: [
        RpcWebSocketUpgradeHandler(procedures: procedures, options: options),
      ],
    ).listen(0, hostname: InternetAddress.loopbackIPv4.address);
    addTearDown(() => server.close(force: true));
    uri = Uri.parse('ws://${server.address.address}:${server.port}/rpc/ws');
  }

  Future<WebSocketRpcTransport> connect(
    RpcBearerTokenProvider provider, {
    Map<String, Object?> headers = const {},
  }) async {
    final transport = await WebSocketRpcTransport.connect(
      uri,
      headers: headers,
      bearerTokenProvider: provider,
    );
    addTearDown(transport.close);
    return transport;
  }

  group('Given a server that accepts tokens in messages', () {
    setUp(
      () => serve(const RpcWebSocketServerOptions(acceptBearerTokens: true)),
    );

    test('When a client sends one Then its calls carry it', () async {
      final transport = await connect(() => 'one');

      expect(await transport.send(_whoAmI), 'Bearer one');
    });

    test(
      'When the upgrade had a header Then the message replaces it',
      () async {
        final transport = await connect(
          () => 'one',
          headers: {'Authorization': 'Bearer upgrade'},
        );

        expect(await transport.send(_whoAmI), 'Bearer one');
      },
    );

    test('When the token is withdrawn Then later calls carry none', () async {
      final tokens = <String?>['one', null].iterator;
      final transport = await connect(() => (tokens..moveNext()).current);

      await transport.refreshBearerToken();

      expect(await transport.send(_whoAmI), isNull);
    });

    test('When it changes Then a running call keeps the old one', () async {
      final tokens = ['one', 'two'].iterator;
      final transport = await connect(() => (tokens..moveNext()).current);

      final running = transport.send(const RpcRequest(method: 'app.slow'));
      await transport.refreshBearerToken();
      final later = await transport.send(_whoAmI);
      release.complete();

      expect(await running, 'Bearer one');
      expect(later, 'Bearer two');
    });

    test('When two clients connect Then neither has the token of the '
        'other', () async {
      final first = await connect(() => 'one');
      final second = await connect(() => null);

      expect(await first.send(_whoAmI), 'Bearer one');
      expect(await second.send(_whoAmI), isNull);
    });
  });

  test('Given a server that does not accept tokens When a client sends one '
      'Then the connection closes with a policy violation', () async {
    await serve(const RpcWebSocketServerOptions());
    final socket = await WebSocket.connect(
      '$uri',
      protocols: const [rpcWebSocketSubprotocol],
    );

    socket.add(
      const RpcWebSocketFrameCodec().encode(const RpcWebSocketAuthFrame('one')),
    );
    await socket.drain<void>().timeout(_deadline);

    expect(socket.closeCode, WebSocketStatus.policyViolation);
    expect(socket.closeReason, contains('acceptBearerTokens'));
  });
}

RpcUnaryProcedure<Null, Object?> _procedure(
  String name,
  FutureOr<Object?> Function(RpcContext context) handler,
) => RpcUnaryProcedure(
  method: 'app.$name',
  metadata: ProcedureMetadata(
    rpcMethod: 'app.$name',
    controllerNamespace: 'app',
    methodName: name,
    outputTypeCode: 'Object?',
  ),
  decodeInput: (_) => null,
  encodeOutput: (output) => output,
  handler: (context, _) => handler(context),
);
