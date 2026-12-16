import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:test/test.dart';

void main() {
  RestUnaryRoute route(String method, String path) => RestUnaryRoute(
    method: method,
    path: path,
    handler: (_, _, parameters) => parameters,
  );

  group('Given a REST route whose path breaks the template grammar', () {
    for (final path in [
      '/a/:id?',
      '/a/:',
      '/a/:9a',
      '/a/:valid-name',
      '/a/{id}',
      '/a/*',
      '/a/:*',
      '/a/prefix-:id',
      '/a/items:batch',
      '/a/:id/b/:id',
      '/a/caf%C3%A9',
      '/a/%20',
      '/a/b?c',
      '/a/b#c',
      '/a/b c',
      'a/:id',
    ]) {
      test('When "$path" is registered then construction throws with the '
          'method and path', () {
        expect(
          () => RestRouteRegistry([route('get', path)]),
          throwsA(
            isA<RestRouteTemplateException>()
                .having((e) => e.template, 'template', path)
                .having(
                  (e) => e.message,
                  'message',
                  contains('REST route GET $path'),
                ),
          ),
        );
      });
    }

    test('When a hand-written RpcHttpRoute breaks the grammar then the app '
        'registry rejects it too', () {
      expect(
        () => RestRouteRegistry([
          RpcHttpRoute.get(
            '/hooks/:id?',
            (_, _, _) => const RpcHttpResponse(statusCode: 204, body: ''),
          ),
        ]),
        throwsA(isA<RestRouteTemplateException>()),
      );
    });

    test('When a grammar error and a duplicate route are both present then '
        'the grammar error wins', () {
      expect(
        () => RestRouteRegistry([
          route('GET', '/a/:id'),
          route('GET', '/a/:id'),
          route('GET', '/b/{id}'),
        ]),
        throwsA(isA<RestRouteTemplateException>()),
      );
    });
  });

  group('Given valid REST route templates', () {
    test('When GET /a/42 is matched against /a/:id then id is bound', () {
      final registry = RestRouteRegistry([route('GET', '/a/:id')]);

      expect(registry.match(method: 'GET', path: '/a/42')?.pathParameters, {
        'id': '42',
      });
    });

    test('When a template has empty segments then parameter slots line up '
        'with request segments', () {
      final registry = RestRouteRegistry([route('GET', '/items//:id/')]);

      expect(registry.match(method: 'GET', path: '/items/5')?.pathParameters, {
        'id': '5',
      });
    });

    test('When a non-ASCII literal is registered then the decoded request '
        'path matches it', () {
      final cafe = route('GET', '/a/café');
      final registry = RestRouteRegistry([cafe]);

      expect(
        registry.match(method: 'GET', path: '/a/caf%C3%A9')?.route,
        same(cafe),
      );
    });

    test('When a valid SSE route with :id is matched then id is bound', () {
      final stream = RestStreamRoute(
        path: '/events/:id',
        handler: (_, _, parameters) => Stream.value(parameters['id']),
      );
      final registry = RestRouteRegistry([stream]);

      final match = registry.match(method: 'GET', path: '/events/7');
      expect(match?.route, same(stream));
      expect(match?.pathParameters, {'id': '7'});
    });

    test('When a duplicate route shape is registered then it still throws a '
        'StateError', () {
      expect(
        () => RestRouteRegistry([
          route('GET', '/a/:id'),
          route('GET', '/a/:other/'),
        ]),
        throwsStateError,
      );
    });
  });
}
