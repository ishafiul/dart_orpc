import 'dart:convert';
import 'dart:io';

import 'package:basic_app/test_support/partner_module.orpc.dart';
import 'package:dart_orpc/dart_orpc.dart';
import 'package:test/test.dart';

void main() {
  late Uri baseUri;
  late HttpClient httpClient;

  setUpAll(() async {
    final app = await const PartnerModule().buildRpcApp();
    final server = await app.listen(
      0,
      hostname: InternetAddress.loopbackIPv4.address,
    );
    addTearDown(() => server.close(gracePeriod: const Duration(seconds: 1)));
    baseUri = Uri.parse('http://${server.address.address}:${server.port}');
    httpClient = HttpClient();
    addTearDown(() => httpClient.close(force: true));
  });

  Future<(int, Object?)> get(Map<String, String> headers) async {
    final request = await httpClient.getUrl(baseUri.resolve('/partner/me'));
    headers.forEach(request.headers.set);
    final response = await request.close();
    return (response.statusCode, jsonDecode(await utf8.decodeStream(response)));
  }

  group('Given the partner module guarded by an API key', () {
    test('When the key is sent over REST Then the partner is bound', () async {
      final (status, body) = await get({partnerHeader: partnerApiKey});

      expect(status, HttpStatus.ok);
      expect(body, 'acme');
    });

    test(
      'When the key is sent by the generated client Then the call passes',
      () async {
        final transport = HttpRpcTransport(baseUrl: baseUri.toString());
        addTearDown(transport.close);
        final client = const PartnerModule().createClient(
          transports: RpcClientTransports.unary(transport),
        );

        final name = await client.partner.whoAmI(
          options: const RpcCallOptions(
            headers: {partnerHeader: partnerApiKey},
          ),
        );

        expect(name, 'acme');
      },
    );

    test('When the key is missing Then the call is UNAUTHORIZED', () async {
      final (status, body) = await get({});

      expect(status, HttpStatus.unauthorized);
      expect(body, {
        'error': {'code': 'UNAUTHORIZED', 'message': 'An API key is required.'},
      });
    });

    test('When the key is wrong Then the call is UNAUTHORIZED', () async {
      final (status, body) = await get({partnerHeader: 'guessed'});

      expect(status, HttpStatus.unauthorized);
      expect(body, {
        'error': {'code': 'UNAUTHORIZED', 'message': 'The API key is invalid.'},
      });
    });

    test('When OpenAPI is read Then it documents the API key scheme', () {
      final document = const PartnerModule().openApiDocument();

      expect(
        document,
        containsPair(
          'components',
          containsPair('securitySchemes', {
            'partnerKey': {
              'type': 'apiKey',
              'in': 'header',
              'name': partnerHeader,
            },
          }),
        ),
      );
      expect(
        document,
        containsPair(
          'paths',
          containsPair(
            '/partner/me',
            containsPair(
              'get',
              containsPair('security', [
                {'partnerKey': <String>[]},
              ]),
            ),
          ),
        ),
      );
    });
  });
}
