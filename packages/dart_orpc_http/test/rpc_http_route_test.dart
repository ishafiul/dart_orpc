import 'dart:convert';
import 'dart:io';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:test/test.dart';

const _tenantKey = RpcContextKey<String>('test.tenant');

final class _DomainError implements Exception {
  const _DomainError();
}

RpcHttpResponse _text(String body, {int statusCode = HttpStatus.ok}) =>
    RpcHttpResponse(
      statusCode: statusCode,
      headers: const {'content-type': 'text/plain; charset=utf-8'},
      body: body,
    );

String _bodyText(RpcHttpResponse response) => switch (response.body) {
  final String text => text,
  final List<int> bytes => utf8.decode(bytes),
  final other => '$other',
};

void main() {
  group('Given an app with hand-written routes', () {
    late RpcHttpApp app;

    setUp(() {
      app = RpcHttpApp(
        procedures: RpcProcedureRegistry([
          RpcUnaryProcedure<Object?, Object?>(
            method: 'order.count',
            metadata: const ProcedureMetadata(
              rpcMethod: 'order.count',
              controllerNamespace: 'order',
              methodName: 'count',
              outputTypeCode: 'int',
            ),
            decodeInput: (raw) => raw,
            encodeOutput: (output) => output,
            handler: (_, _) => 3,
          ),
        ]),
        restRoutes: RestRouteRegistry([
          RestUnaryRoute(
            method: 'GET',
            path: '/orders',
            handler: (_, _, _) => const <Object?>[],
          ),
        ]),
        middleware: [
          (next) =>
              (request) => next(
                request.copyWith(
                  bindings: request.bindings.withValue(_tenantKey, 'acme'),
                ),
              ),
        ],
        serverOptions: RpcHttpServerOptions(
          mapError: (error, _) => error is _DomainError
              ? RpcException.conflict('Domain conflict.')
              : null,
        ),
        routes: [
          RpcHttpRoute.post(
            '/webhooks/:provider',
            (context, request, path) => _text(
              '${path['provider']} ${context.binding(_tenantKey)} '
              '${request.body}',
            ),
          ),
          RpcHttpRoute.get(
            '/stats',
            (context, _, _) async =>
                _text('orders=${await context.invoke('order.count')}'),
          ),
          RpcHttpRoute.get(
            '/fail/domain',
            (_, _, _) => throw const _DomainError(),
          ),
          RpcHttpRoute.get(
            '/fail/rpc',
            (_, _, _) => throw RpcException.forbidden('No.'),
          ),
          RpcHttpRoute.get('/controlled', (context, _, _) {
            context.binding(rpcHttpResponseKey)!.headers['x-extra'] = '1';
            return _text('ok');
          }),
          RpcHttpRoute.get(
            '/events',
            (_, _, _) => RpcHttpResponse.streaming(
              statusCode: HttpStatus.ok,
              headers: const {'content-type': 'text/event-stream'},
              body: Stream.fromIterable([utf8.encode('data: 1\n\n')]),
            ),
          ),
        ],
      );
    });

    tearDown(() => app.close());

    Future<RpcHttpResponse> send(String method, String path, {String? body}) =>
        app.handler(
          RpcHttpRequest(method: method, path: path, body: body ?? ''),
        );

    test('When a route matches then its handler answers with path parameters '
        'and middleware bindings', () async {
      final response = await send('POST', '/webhooks/stripe', body: 'hi');

      expect(response.statusCode, HttpStatus.ok);
      expect(response.headers['content-type'], 'text/plain; charset=utf-8');
      expect(_bodyText(response), 'stripe acme hi');
    });

    test(
      'When a handler invokes a procedure then it runs in-process',
      () async {
        expect(_bodyText(await send('GET', '/stats')), 'orders=3');
      },
    );

    test('When a known path gets another method then it answers 405 with '
        'Allow', () async {
      final response = await send('GET', '/webhooks/stripe');

      expect(response.statusCode, HttpStatus.methodNotAllowed);
      expect(response.headers['allow'], 'OPTIONS, POST');
    });

    test('When a GET route gets HEAD then the GET handler answers', () async {
      expect((await send('HEAD', '/stats')).statusCode, HttpStatus.ok);
    });

    test(
      'When the handler throws a domain error then mapError answers it',
      () async {
        final response = await send('GET', '/fail/domain');

        expect(response.statusCode, HttpStatus.conflict);
        expect(jsonDecode(_bodyText(response)), {
          'error': {'code': 'CONFLICT', 'message': 'Domain conflict.'},
        });
      },
    );

    test(
      'When the handler throws an RpcException then its status answers',
      () async {
        expect(
          (await send('GET', '/fail/rpc')).statusCode,
          HttpStatus.forbidden,
        );
      },
    );

    test(
      'When the handler uses the response control then it applies',
      () async {
        expect((await send('GET', '/controlled')).headers['x-extra'], '1');
      },
    );

    test('When the handler streams then the response streams', () async {
      final response = await send('GET', '/events');
      final content = response.content as RpcStreamingHttpBody;

      expect(await content.chunks.map(utf8.decode).join(), 'data: 1\n\n');
    });

    test('When generated routes coexist then both are served', () async {
      expect((await send('GET', '/orders')).statusCode, HttpStatus.ok);
    });
  });

  test('Given a route that repeats a generated route When the app is built '
      'then it throws', () {
    expect(
      () => RpcHttpApp(
        procedures: RpcProcedureRegistry(const []),
        restRoutes: RestRouteRegistry([
          RestUnaryRoute(
            method: 'GET',
            path: '/a/:id',
            handler: (_, _, _) => 1,
          ),
        ]),
        routes: [RpcHttpRoute.get('/a/:other', (_, _, _) => _text(''))],
      ),
      throwsStateError,
    );
  });

  test('Given a route under /rpc When the app is built then it throws', () {
    expect(
      () => RpcHttpApp(
        procedures: RpcProcedureRegistry(const []),
        routes: [RpcHttpRoute.post('/rpc/hook', (_, _, _) => _text(''))],
      ),
      throwsArgumentError,
    );
  });
}
