import 'dart:convert';
import 'dart:io';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:dart_orpc_websocket/dart_orpc_websocket.dart';
import 'package:test/test.dart';

void main() {
  late RpcHttpServer server;
  late List<RpcHttpErrorEvent> events;

  Future<void> start({RpcHttpCsrfOptions? csrf, CorsOptions? cors}) async {
    events = [];
    final procedures = RpcProcedureRegistry(const []);
    server = await RpcHttpApp(
      procedures: procedures,
      serverOptions: RpcHttpServerOptions(
        csrf: csrf,
        cors: cors,
        onError: events.add,
      ),
      upgradeHandlers: [RpcWebSocketUpgradeHandler(procedures: procedures)],
    ).listen(0, hostname: InternetAddress.loopbackIPv4.address);
    addTearDown(() => server.close(force: true));
  }

  String sameOrigin() => 'http://127.0.0.1:${server.port}';

  /// Sends a WebSocket upgrade with [headers] and returns the status.
  Future<int> upgrade(Map<String, String> headers) async {
    final client = HttpClient();
    addTearDown(() => client.close(force: true));
    final request = await client.getUrl(
      Uri.parse('http://127.0.0.1:${server.port}/rpc/ws'),
    );
    request.headers
      ..set(HttpHeaders.connectionHeader, 'Upgrade')
      ..set(HttpHeaders.upgradeHeader, 'websocket')
      ..set('sec-websocket-version', '13')
      ..set('sec-websocket-key', base64.encode(List<int>.filled(16, 1)))
      ..set('sec-websocket-protocol', rpcWebSocketSubprotocol);
    headers.forEach(request.headers.set);
    final response = await request.close();
    final status = response.statusCode;
    await response.drain<void>().catchError((_) {});
    return status;
  }

  group('Given the default CSRF options', () {
    setUp(start);

    test('When an upgrade comes from another site Then it gets 403', () async {
      expect(
        await upgrade({'origin': 'https://evil.example'}),
        HttpStatus.forbidden,
      );
      expect(events.single.error, isA<RpcException>());
    });

    test('When Sec-Fetch-Site says cross-site Then it gets 403', () async {
      expect(
        await upgrade({'origin': sameOrigin(), 'sec-fetch-site': 'cross-site'}),
        HttpStatus.forbidden,
      );
    });

    test('When the origin is null Then it gets 403', () async {
      expect(await upgrade({'origin': 'null'}), HttpStatus.forbidden);
    });

    test(
      'When an upgrade comes from the same origin Then it is accepted',
      () async {
        expect(
          await upgrade({'origin': sameOrigin()}),
          HttpStatus.switchingProtocols,
        );
      },
    );

    test('When an upgrade has no Origin Then it is accepted', () async {
      expect(await upgrade({}), HttpStatus.switchingProtocols);
    });

    test(
      'When a cross-site client connects Then WebSocket.connect fails',
      () async {
        await expectLater(
          WebSocket.connect(
            'ws://127.0.0.1:${server.port}/rpc/ws',
            protocols: const [rpcWebSocketSubprotocol],
            headers: {'origin': 'https://evil.example'},
          ),
          throwsA(isA<WebSocketException>()),
        );
      },
    );
  });

  group('Given trusted origins', () {
    test('When the origin is in trustedOrigins Then it is accepted', () async {
      await start(
        csrf: const RpcHttpCsrfOptions(trustedOrigins: ['https://app.example']),
      );

      expect(
        await upgrade({'origin': 'https://app.example'}),
        HttpStatus.switchingProtocols,
      );
    });

    test('When CORS allows the origin exactly Then it is accepted', () async {
      await start(
        cors: const CorsOptions(allowedOrigins: ['https://app.example']),
      );

      expect(
        await upgrade({'origin': 'https://app.example'}),
        HttpStatus.switchingProtocols,
      );
      expect(
        await upgrade({'origin': 'https://evil.example'}),
        HttpStatus.forbidden,
      );
    });

    test('When CORS allows any origin Then a cross-site upgrade still gets '
        '403', () async {
      await start(cors: const CorsOptions(allowOrigin: '*'));

      expect(
        await upgrade({'origin': 'https://evil.example'}),
        HttpStatus.forbidden,
      );
    });
  });

  test('Given the CSRF check is disabled When an upgrade comes from another '
      'site Then it is accepted', () async {
    await start(csrf: RpcHttpCsrfOptions.disabled);

    expect(
      await upgrade({'origin': 'https://evil.example'}),
      HttpStatus.switchingProtocols,
    );
  });
}
