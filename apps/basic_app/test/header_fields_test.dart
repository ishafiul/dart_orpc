import 'dart:io';

import 'package:basic_app/test_support/search_module.orpc.dart';
import 'package:dart_orpc/dart_orpc.dart';
import 'package:test/test.dart';

const _tenant = 7;
const _text = 'hello';

const _inputWithOtherHeaderValues = TenantSearchDto(
  tenant: 1,
  status: SearchStatus.open,
  text: _text,
);

void main() {
  group('Given a procedure with required header fields', () {
    late RpcHttpServer server;
    final clients = <String, SearchClientRoot>{};

    setUpAll(() async {
      final app = await const SearchModule().buildRpcApp(
        webSocket: const RpcWebSocketServerOptions(),
      );
      server = await app.listen(
        0,
        hostname: InternetAddress.loopbackIPv4.address,
      );
      addTearDown(() => server.close(force: true));
      final authority = '${server.address.address}:${server.port}';
      final http = HttpRpcTransport(baseUrl: 'http://$authority');
      addTearDown(http.close);
      final webSocket = await WebSocketRpcTransport.connect(
        Uri.parse('ws://$authority/rpc/ws'),
      );
      addTearDown(webSocket.close);
      clients['HTTP'] = const SearchModule().createClient(
        transports: RpcClientTransports.duplex(http),
      );
      clients['WebSocket'] = const SearchModule().createClient(
        transports: RpcClientTransports.duplex(webSocket),
      );
    });

    for (final transport in ['HTTP', 'WebSocket']) {
      test('When the client calls it over $transport Then the handler gets '
          'them', () async {
        final echo = await clients[transport]!.search.byTenant(
          _inputWithOtherHeaderValues,
          requestOptions: const SearchByTenantRequestOptions(
            tenant: _tenant,
            status: SearchStatus.onHold,
          ),
        );

        expect(echo.ids, [_tenant]);
        expect(echo.status, SearchStatus.onHold);
        expect(echo.tags, [_text]);
      });

      test('When the client subscribes over $transport Then the handler gets '
          'them', () async {
        final echo = await clients[transport]!.search
            .watchTenant(
              _inputWithOtherHeaderValues,
              requestOptions: const SearchWatchTenantRequestOptions(
                tenant: _tenant,
                status: SearchStatus.onHold,
              ),
            )
            .single;

        expect(echo.ids, [_tenant]);
        expect(echo.status, SearchStatus.onHold);
      });
    }
  });
}
