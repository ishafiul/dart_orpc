import 'dart:io';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:test/test.dart';

const _docsHtml = '<html>docs</html>';

void main() {
  for (final compress in [false, true]) {
    group('Given built-in endpoints with compress: $compress', () {
      late HttpClient client;
      late Uri baseUri;

      setUpAll(() async {
        final files = Directory.systemTemp.createTempSync('orpc_head');
        addTearDown(() => files.deleteSync(recursive: true));
        File('${files.path}/a.txt').writeAsStringSync('some text');
        final app = RpcHttpApp(
          procedures: RpcProcedureRegistry(const []),
          restRoutes: RestRouteRegistry([
            RestUnaryRoute(
              method: 'GET',
              path: '/item',
              handler: (_, _, _) => 'item',
            ),
          ]),
          health: const RpcHttpHealthOptions(
            livenessPath: '/live',
            readinessPath: '/ready',
          ),
          metrics: const RpcHttpMetricsOptions(),
          staticAssets: RpcHttpStaticOptions(
            path: '/files',
            directory: files.path,
          ),
          docsHtml: _docsHtml,
          openApiDocument: const {'openapi': '3.0.3'},
          serverOptions: RpcHttpServerOptions(compress: compress),
        );
        final server = await app.listen(0, hostname: '127.0.0.1');
        addTearDown(() => server.close(force: true));
        baseUri = Uri.parse('http://127.0.0.1:${server.port}');
        client = HttpClient()..autoUncompress = false;
        addTearDown(() => client.close(force: true));
      });

      Future<(HttpClientResponse, int)> send(String method, String path) async {
        final request = await client.openUrl(method, baseUri.resolve(path));
        final response = await request.close();
        final size = await response.fold(0, (sum, part) => sum + part.length);
        return (response, size);
      }

      for (final path in [
        '/health',
        '/live',
        '/ready',
        '/metrics',
        '/docs',
        '/openapi.json',
        '/item',
        '/files/a.txt',
      ]) {
        test('When HEAD $path is sent Then it has the head of GET and no '
            'body', () async {
          final (get, _) = await send('GET', path);
          final (head, size) = await send('HEAD', path);

          expect(head.statusCode, HttpStatus.ok);
          expect(size, 0);
          for (final name in ['content-type', 'content-encoding', 'vary']) {
            expect(head.headers.value(name), get.headers.value(name));
          }
          expect(
            head.headers.value('content-length'),
            anyOf(isNull, isNot('0')),
          );
          // Metrics and the health timestamp change between requests. A
          // gzipped file has no known length.
          final sameLength =
              const {'/docs', '/openapi.json', '/item'}.contains(path) ||
              (path == '/files/a.txt' && !compress);
          if (sameLength) {
            expect(
              head.headers.value('content-length'),
              get.headers.value('content-length'),
            );
          }
        });
      }
    });
  }
}
