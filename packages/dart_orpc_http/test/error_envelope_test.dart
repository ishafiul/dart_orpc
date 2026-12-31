import 'dart:convert';
import 'dart:io';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:test/test.dart';

void main() {
  late Directory staticDirectory;

  setUp(() {
    staticDirectory = Directory.systemTemp.createTempSync('error_envelope');
    File('${staticDirectory.path}/index.html').writeAsStringSync('<p>hi</p>');
  });

  tearDown(() => staticDirectory.deleteSync(recursive: true));

  RpcHttpHandler handlerWith({
    JsonObject? openApiDocument,
    String? docsHtml,
    bool staticAssets = false,
  }) => createRpcHttpHandler(
    procedures: RpcProcedureRegistry(const []),
    openApiDocument: openApiDocument,
    docsHtml: docsHtml,
    staticAssets: staticAssets
        ? RpcHttpStaticOptions(path: '/assets', directory: staticDirectory.path)
        : null,
    health: const RpcHttpHealthOptions(),
    metrics: const RpcHttpMetricsOptions(),
  );

  Future<(RpcHttpResponse, Object?)> send(
    RpcHttpHandler handler,
    String method,
    String path,
  ) async {
    final response = await handler(RpcHttpRequest(method: method, path: path));
    final body = response.body;
    return (
      response,
      jsonDecode(body is List<int> ? utf8.decode(body) : body! as String),
    );
  }

  group('Given a path nothing serves', () {
    test(
      'When it is requested Then the answer is a NOT_FOUND envelope',
      () async {
        final (response, body) = await send(handlerWith(), 'GET', '/missing');

        expect(response.statusCode, HttpStatus.notFound);
        expect(response.headers['content-type'], contains('application/json'));
        expect(body, {
          'error': {
            'code': 'NOT_FOUND',
            'message': 'No endpoint matches this path.',
          },
        });
      },
    );

    test(
      'When OpenAPI and docs are not configured Then their paths are NOT_FOUND',
      () async {
        final handler = handlerWith();

        for (final path in ['/openapi.json', '/docs']) {
          final (response, body) = await send(handler, 'GET', path);

          expect(response.statusCode, HttpStatus.notFound, reason: path);
          expect(
            (body! as JsonObject)['error'],
            containsPair('code', 'NOT_FOUND'),
            reason: path,
          );
        }
      },
    );

    test('When a static asset is missing Then it is NOT_FOUND', () async {
      final (response, body) = await send(
        handlerWith(staticAssets: true),
        'GET',
        '/assets/missing.js',
      );

      expect(response.statusCode, HttpStatus.notFound);
      expect((body! as JsonObject)['error'], containsPair('code', 'NOT_FOUND'));
    });
  });

  group('Given an endpoint asked with a method it does not accept', () {
    late RpcHttpHandler handler;

    setUp(() {
      handler = handlerWith(
        openApiDocument: const {'openapi': '3.0.3'},
        docsHtml: '<html></html>',
        staticAssets: true,
      );
    });

    for (final (method, path, allow, message) in [
      ('GET', '/rpc', 'POST', 'RPC endpoint only accepts POST requests.'),
      (
        'POST',
        '/openapi.json',
        'GET, HEAD',
        'OpenAPI endpoint only accepts GET and HEAD requests.',
      ),
      (
        'POST',
        '/docs',
        'GET, HEAD',
        'Docs endpoint only accepts GET and HEAD requests.',
      ),
      (
        'POST',
        '/health',
        'GET, HEAD',
        'Health endpoint only accepts GET and HEAD requests.',
      ),
      (
        'POST',
        '/metrics',
        'GET, HEAD',
        'Metrics endpoint only accepts GET and HEAD requests.',
      ),
      (
        'POST',
        '/assets/index.html',
        'GET, HEAD',
        'Static assets only accept GET or HEAD requests.',
      ),
    ]) {
      test(
        'When $method $path is sent Then it answers METHOD_NOT_ALLOWED',
        () async {
          final (response, body) = await send(handler, method, path);

          expect(response.statusCode, HttpStatus.methodNotAllowed);
          expect(response.headers['allow'], allow);
          expect(body, {
            'error': {'code': 'METHOD_NOT_ALLOWED', 'message': message},
          });
        },
      );
    }
  });
}
