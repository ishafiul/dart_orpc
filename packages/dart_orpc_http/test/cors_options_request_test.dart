import 'dart:io';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:test/test.dart';

const _origin = 'https://app.example.com';

void main() {
  group('Given a server with CORS', () {
    late HttpClient client;
    late Uri baseUri;

    setUpAll(() async {
      final app = RpcHttpApp(
        procedures: RpcProcedureRegistry(const []),
        health: const RpcHttpHealthOptions(),
        serverOptions: const RpcHttpServerOptions(cors: CorsOptions()),
        restRoutes: RestRouteRegistry([
          RestUnaryRoute(
            method: 'GET',
            path: '/items',
            handler: (_, _, _) => 'items',
          ),
          RestUnaryRoute(
            method: 'OPTIONS',
            path: '/custom',
            handler: (_, _, _) => 'mine',
          ),
        ]),
      );
      final server = await app.listen(0, hostname: '127.0.0.1');
      addTearDown(() => server.close(force: true));
      baseUri = Uri.parse('http://127.0.0.1:${server.port}');
      client = HttpClient();
      addTearDown(() => client.close(force: true));
    });

    Future<HttpClientResponse> options(
      String path, [
      Map<String, String> headers = const {},
    ]) async {
      final request = await client.openUrl('OPTIONS', baseUri.resolve(path));
      headers.forEach(request.headers.set);
      final response = await request.close();
      await response.drain<void>();
      return response;
    }

    for (final (name, headers) in [
      ('without an Origin', <String, String>{}),
      ('without Access-Control-Request-Method', {'origin': _origin}),
    ]) {
      test('When OPTIONS comes $name Then the endpoint answers it', () async {
        final health = await options('/health', headers);
        final rest = await options('/items', headers);
        final missing = await options('/nope', headers);
        final custom = await options('/custom', headers);

        expect(health.statusCode, HttpStatus.methodNotAllowed);
        expect(health.headers.value('allow'), contains('GET'));
        expect(rest.statusCode, HttpStatus.noContent);
        expect(rest.headers.value('allow'), 'GET, HEAD, OPTIONS');
        expect(missing.statusCode, HttpStatus.notFound);
        expect(custom.statusCode, HttpStatus.ok);
        expect(custom.headers.value('access-control-allow-origin'), '*');
      });
    }

    test('When it is a preflight Then CORS answers it', () async {
      final response = await options('/items', {
        'origin': _origin,
        'access-control-request-method': 'GET',
      });

      expect(response.statusCode, HttpStatus.noContent);
      expect(response.headers.value('allow'), isNull);
      expect(
        response.headers.value('access-control-allow-methods'),
        contains('GET'),
      );
    });
  });
}
