import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:test/test.dart';

/// Routes that answer without waiting skip every Future on the way; these
/// check that they still behave like routes that wait.
void main() {
  Future<Uri> serve(RpcHttpApp app) async {
    final server = await app.listen(0, hostname: '127.0.0.1');
    addTearDown(() => server.close(force: true));
    return Uri.parse('http://127.0.0.1:${server.port}');
  }

  HttpClient client() {
    final result = HttpClient();
    addTearDown(() => result.close(force: true));
    return result;
  }

  Future<(int, Map<String, Object?>)> getJson(
    Uri base,
    String path, {
    Map<String, String> headers = const {},
  }) async {
    final request = await client().getUrl(base.resolve(path));
    headers.forEach(request.headers.set);
    final response = await request.close();
    final body = await utf8.decodeStream(response);
    return (response.statusCode, jsonDecode(body) as Map<String, Object?>);
  }

  RpcHttpApp app(
    List<RegisteredRestRoute> routes, {
    RpcContextFactory? contextFactory,
    List<RpcHttpMiddleware> middleware = const [],
    void Function(RpcHttpErrorEvent)? onError,
  }) => RpcHttpApp(
    procedures: RpcProcedureRegistry(const []),
    restRoutes: RestRouteRegistry(routes),
    contextFactory: contextFactory,
    middleware: middleware,
    serverOptions: RpcHttpServerOptions(onError: onError),
  );

  group('Given a route that throws without waiting', () {
    test('When it throws an RpcException Then the client gets it', () async {
      final errors = <Object>[];
      final base = await serve(
        app([
          RestUnaryRoute(
            method: 'GET',
            path: '/missing',
            handler: (_, _, _) => throw RpcException.notFound('No such item.'),
          ),
        ], onError: (event) => errors.add(event.error)),
      );

      final (status, body) = await getJson(base, '/missing');

      expect(status, 404);
      expect((body['error']! as Map)['message'], 'No such item.');
      expect(errors, [isA<RpcException>()]);
    });

    test('When it throws another error Then it is an internal error', () async {
      final errors = <Object>[];
      final base = await serve(
        app([
          RestUnaryRoute(
            method: 'GET',
            path: '/broken',
            handler: (_, _, _) => throw StateError('secret detail'),
          ),
        ], onError: (event) => errors.add(event.error)),
      );

      final (status, body) = await getJson(base, '/broken');

      expect(status, 500);
      expect(jsonEncode(body), isNot(contains('secret detail')));
      expect(errors, [isA<StateError>()]);
    });
  });

  group('Given a route that waits', () {
    test('When the client disconnects Then the route is cancelled', () async {
      final started = Completer<void>();
      final cancelled = Completer<void>();
      final base = await serve(
        app([
          RestUnaryRoute(
            method: 'GET',
            path: '/slow',
            handler: (context, _, _) async {
              started.complete();
              await context.cancellation.cancelled;
              cancelled.complete();
              return 'late';
            },
          ),
        ]),
      );
      final socket = await Socket.connect(base.host, base.port);
      socket.write('GET /slow HTTP/1.1\r\nHost: localhost\r\n\r\n');
      await socket.flush();
      await started.future.timeout(const Duration(seconds: 2));

      socket.destroy();

      await cancelled.future.timeout(const Duration(seconds: 2));
    });
  });

  group('Given a route that reads request headers', () {
    test(
      'When headers arrive Then they are lowercase, joined and read-only',
      () async {
        Object? writeError;
        final base = await serve(
          app([
            RestUnaryRoute(
              method: 'GET',
              path: '/headers',
              handler: (context, _, _) {
                try {
                  context.headers['x-added'] = 'no';
                } on UnsupportedError catch (error) {
                  writeError = error;
                }
                return {
                  'token': context.headerValue('X-Token'),
                  'direct': context.headers['x-token'],
                  'mixedCase': context.headers['X-Token'],
                  'hasToken': context.headers.containsKey('x-token'),
                };
              },
            ),
          ]),
        );

        final (status, body) = await getJson(
          base,
          '/headers',
          headers: {'X-Token': 'abc'},
        );

        expect(status, 200);
        expect(body, {
          'token': 'abc',
          'direct': 'abc',
          'mixedCase': null,
          'hasToken': true,
        });
        expect(writeError, isA<UnsupportedError>());
      },
    );
  });

  group('Given a context factory', () {
    for (final (name, factory) in <(String, RpcContextFactory)>[
      (
        'that answers at once',
        (request) => RpcContext(
          headers: request.headers,
          bindings: const RpcContextBindings.empty().withValue(_userKey, 'u1'),
        ),
      ),
      (
        'that waits',
        (request) async => RpcContext(
          headers: request.headers,
          bindings: const RpcContextBindings.empty().withValue(_userKey, 'u1'),
        ),
      ),
    ]) {
      test('When it is $name Then the route gets its bindings', () async {
        final base = await serve(
          app([
            RestUnaryRoute(
              method: 'GET',
              path: '/me',
              handler: (context, _, _) => {
                'user': context.binding(_userKey),
                'requestId': context.binding(rpcRequestIdKey) != null,
              },
            ),
          ], contextFactory: factory),
        );

        final (status, body) = await getJson(base, '/me');

        expect(status, 200);
        expect(body, {'user': 'u1', 'requestId': true});
      });
    }
  });

  group('Given middleware around a route that answers at once', () {
    test('When it calls next Then it gets a Future', () async {
      Object? nextResult;
      final base = await serve(
        app(
          [
            RestUnaryRoute(
              method: 'GET',
              path: '/ok',
              handler: (_, _, _) => {'ok': true},
            ),
          ],
          middleware: [
            (next) => (request) {
              final result = next(request);
              nextResult = result;
              return result;
            },
          ],
        ),
      );

      final (status, body) = await getJson(base, '/ok');

      expect(status, 200);
      expect(body, {'ok': true});
      expect(nextResult, isA<Future<RpcHttpResponse>>());
    });
  });
}

const _userKey = RpcContextKey<String>('test.user');
