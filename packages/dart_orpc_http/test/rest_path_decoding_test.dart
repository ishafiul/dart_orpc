import 'dart:convert';
import 'dart:io';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:test/test.dart';

RpcHttpResponse _json(Object? value) => RpcHttpResponse(
  statusCode: HttpStatus.ok,
  headers: const {'content-type': 'application/json; charset=utf-8'},
  body: jsonEncode(value),
);

Object? _decoded(RpcHttpResponse response) =>
    jsonDecode(switch (response.body) {
      final String text => text,
      final List<int> bytes => utf8.decode(bytes),
      final other => '$other',
    });

RpcHttpRoute _echo(String path) => RpcHttpRoute.get(
  path,
  (context, request, parameters) => _json({
    'route': path,
    'parameters': parameters,
    'context': context.path,
    'request': request.path,
  }),
);

RpcHttpApp _app() => RpcHttpApp(
  procedures: RpcProcedureRegistry(const []),
  routes: [
    _echo('/users/:id'),
    _echo('/users/:id/files/:name'),
    _echo('/admin/users'),
    _echo('/café'),
    _echo('/tools@list'),
  ],
);

void main() {
  group('Given routes with path parameters', () {
    late RpcHttpApp app;

    setUp(() => app = _app());
    tearDown(() => app.close());

    Future<RpcHttpResponse> get(String path) async =>
        app.handler(RpcHttpRequest(method: 'GET', path: path));

    for (final (path, id) in const [
      ('/users/john%20doe', 'john doe'),
      ('/users/%E2%9C%93', '✓'),
      ('/users/a%2Fb', 'a/b'),
      ('/users/a%2fb', 'a/b'),
      ('/users/100%25', '100%'),
      ('/users/%252F', '%2F'),
      ('/users/a+b', 'a+b'),
      ('/users/a%3Fb%23c', 'a?b#c'),
    ]) {
      test('When $path is requested then the parameter is $id', () async {
        final response = await get(path);

        expect(response.statusCode, HttpStatus.ok);
        expect((_decoded(response)! as Map)['parameters'], {'id': id});
      });
    }

    test('When several segments are encoded then each is decoded', () async {
      final response = await get('/users/a%20b/files/c%2Fd.txt');

      expect((_decoded(response)! as Map)['parameters'], {
        'id': 'a b',
        'name': 'c/d.txt',
      });
    });

    test('When a literal segment is encoded then it still matches', () async {
      final unicode = await get('/caf%C3%A9');
      final punctuation = await get('/tools%40list');

      expect((_decoded(unicode)! as Map)['route'], '/café');
      expect((_decoded(punctuation)! as Map)['route'], '/tools@list');
    });

    test(
      'When an encoded slash spells a literal route then it does not match',
      () async {
        final literal = await get('/admin%2Fusers');
        final parameter = await get('/users/%2F..%2Fadmin');

        expect(literal.statusCode, HttpStatus.notFound);
        expect((_decoded(parameter)! as Map)['route'], '/users/:id');
      },
    );

    test('When the context reads the path then it is decoded', () async {
      final body = _decoded(await get('/users/john%20doe'))! as Map;

      expect(body['context'], '/users/john doe');
      expect(body['request'], '/users/john%20doe');
    });

    test('When the context path has a slash, percent or control character '
        'then those stay encoded', () async {
      final response = await get('/users/a%2Fb%25c%0D%0A%20d');

      expect(
        (_decoded(response)! as Map)['context'],
        '/users/a%2Fb%25c%0D%0A d',
      );
    });

    for (final path in const [
      '/users/%E2',
      '/users/%FF',
      '/users/%C0%AF',
      '/users/%ED%A0%80',
      '/users/ok/files/%E2',
    ]) {
      test('When $path is requested then it is a bad request', () async {
        final response = await get(path);

        expect(response.statusCode, HttpStatus.badRequest);
        expect(
          ((_decoded(response)! as Map)['error'] as Map)['code'],
          'BAD_REQUEST',
        );
      });
    }

    test('When an unmatched path is malformed then it is not found', () async {
      final response = await get('/nothing/%E2');

      expect(response.statusCode, HttpStatus.notFound);
    });

    test(
      'When the registry matches a malformed path then there is no match',
      () {
        final registry = RestRouteRegistry([_echo('/users/:id')]);

        expect(registry.match(method: 'GET', path: '/users/%E2'), isNull);
      },
    );
  });

  group('Given a listening app', () {
    late RpcHttpApp app;
    late RpcHttpServer server;
    late HttpClient client;

    setUp(() async {
      app = _app();
      server = await app.listen(0, hostname: '127.0.0.1');
      client = HttpClient();
    });

    tearDown(() async {
      client.close(force: true);
      await server.close(force: true);
    });

    Future<(int, Object?)> get(String path) async {
      final request = await client.getUrl(
        Uri.parse('http://127.0.0.1:${server.port}$path'),
      );
      final response = await request.close();
      return (
        response.statusCode,
        jsonDecode(await utf8.decodeStream(response)),
      );
    }

    test(
      'When a path is percent-encoded then parameters arrive decoded',
      () async {
        final (status, body) = await get(
          '/users/john%20doe/files/a%2Fb%E2%9C%93',
        );

        expect(status, HttpStatus.ok);
        expect((body! as Map)['parameters'], {
          'id': 'john doe',
          'name': 'a/b✓',
        });
        expect((body as Map)['context'], '/users/john doe/files/a%2Fb✓');
      },
    );

    for (final path in ['//admin/users', '/admin//users']) {
      test('When $path repeats a slash then the context path is that of the '
          'matched route', () async {
        final (status, body) = await get(path);

        expect(status, HttpStatus.ok);
        expect((body! as Map)['context'], '/admin/users');
      });
    }

    test('When the path looks like a host then nothing before it is '
        'dropped', () async {
      final (status, _) = await get('//evil/admin/users');

      expect(status, HttpStatus.notFound);
    });

    test('When an escape is not UTF-8 then it is a bad request', () async {
      final (status, body) = await get('/users/%E2');

      expect(status, HttpStatus.badRequest);
      expect(((body! as Map)['error'] as Map)['code'], 'BAD_REQUEST');
    });
  });
}
