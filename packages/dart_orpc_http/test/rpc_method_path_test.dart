import 'dart:convert';
import 'dart:io';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:test/test.dart';

const _metadata = ProcedureMetadata(
  rpcMethod: 'user.echo',
  controllerNamespace: 'user',
  methodName: 'echo',
  outputTypeCode: 'JsonObject',
);

void main() {
  group('Given an app that serves POST /rpc/{method}', () {
    late RpcHttpHandler handler;
    late List<Object> reported;

    setUp(() {
      reported = [];
      handler = createRpcHttpHandler(
        procedures: RpcProcedureRegistry([
          RpcUnaryProcedure<Object?, JsonObject>(
            method: 'user.echo',
            metadata: _metadata,
            decodeInput: (rawInput) => rawInput,
            encodeOutput: (output) => output,
            handler: (context, input) => {'input': input, 'path': context.path},
          ),
          RpcStreamProcedure<Object?, int>(
            method: 'user.count',
            metadata: const ProcedureMetadata(
              rpcMethod: 'user.count',
              controllerNamespace: 'user',
              methodName: 'count',
              kind: RpcProcedureKind.serverStream,
              outputTypeCode: 'int',
            ),
            decodeInput: (rawInput) => rawInput,
            encodeOutput: (output) => output,
            handler: (_, _) => Stream.value(1),
          ),
        ]),
      );
    });

    Future<(int, Object?)> post(
      String path, {
      String body = '',
      Map<String, String> headers = const {'content-type': 'application/json'},
    }) async {
      final response = await handler(
        RpcHttpRequest(
          method: 'POST',
          path: path,
          body: body,
          headers: headers,
          onError: (error, _) => reported.add(error),
        ),
      );
      return (response.statusCode, jsonDecode(response.body as String));
    }

    test('When the body is JSON then it is the input', () async {
      final (status, body) = await post(
        '/rpc/user.echo',
        body: jsonEncode({'id': 7}),
      );

      expect(status, HttpStatus.ok);
      expect(body, {
        'data': {
          'input': {'id': 7},
          'path': '/rpc/user.echo',
        },
      });
    });

    test('When the body is empty then there is no input', () async {
      final (status, body) = await post('/rpc/user.echo', body: ' \n');

      expect(status, HttpStatus.ok);
      expect((body! as Map)['data'], containsPair('input', null));
    });

    test('When the body is a JSON scalar then it is the input', () async {
      final (_, body) = await post('/rpc/user.echo', body: '"ada"');

      expect((body! as Map)['data'], containsPair('input', 'ada'));
    });

    test('When the method is percent-encoded then it is decoded', () async {
      final (status, _) = await post('/rpc/user%2Eecho');

      expect(status, HttpStatus.ok);
    });

    for (final escape in ['%ff', '%zz', 'é%20']) {
      test('When the method holds the malformed escape $escape then it answers '
          'BAD_REQUEST', () async {
        final (status, body) = await post('/rpc/$escape');

        expect(status, HttpStatus.badRequest);
        expect(((body! as Map)['error'] as Map)['code'], 'BAD_REQUEST');
      });
    }

    test('When the method is unknown then it answers NOT_FOUND', () async {
      final (status, body) = await post('/rpc/user.missing');

      expect(status, HttpStatus.notFound);
      expect(body, {
        'error': {
          'code': 'NOT_FOUND',
          'message': 'No RPC procedure registered for "user.missing".',
        },
      });
    });

    test(
      'When the procedure is a stream then it answers BAD_REQUEST',
      () async {
        final (status, body) = await post('/rpc/user.count');

        expect(status, HttpStatus.badRequest);
        expect(
          ((body! as Map)['error'] as Map)['message'],
          'RPC procedure "user.count" is a server stream, not a unary call.',
        );
      },
    );

    test('When the body is not JSON then it answers BAD_REQUEST and reports '
        'where parsing failed', () async {
      final (status, body) = await post('/rpc/user.echo', body: '{');

      expect(status, HttpStatus.badRequest);
      expect(
        ((body! as Map)['error'] as Map)['message'],
        'RPC request body must be valid JSON.',
      );
      expect(reported, [isA<FormatException>()]);
    });

    test('When the content type is not JSON then it answers '
        'UNSUPPORTED_MEDIA_TYPE', () async {
      final (status, _) = await post(
        '/rpc/user.echo',
        body: 'id=7',
        headers: {'content-type': 'application/x-www-form-urlencoded'},
      );

      expect(status, HttpStatus.unsupportedMediaType);
    });

    test(
      'When the method is not POST then it answers 405 allowing POST',
      () async {
        final response = await handler(
          const RpcHttpRequest(method: 'GET', path: '/rpc/user.echo'),
        );

        expect(response.statusCode, HttpStatus.methodNotAllowed);
        expect(response.headers['allow'], 'POST');
      },
    );

    test('When the path is /rpc/ then it is the envelope endpoint', () async {
      final (status, body) = await post(
        '/rpc/',
        body: jsonEncode({'method': 'user.echo', 'input': 1}),
      );

      expect(status, HttpStatus.ok);
      expect((body! as Map)['data'], containsPair('input', 1));
    });
  });

  group('Given REST routes', () {
    RestUnaryRoute route(String path) =>
        RestUnaryRoute(method: 'GET', path: path, handler: (_, _, _) => null);

    for (final path in ['/rpc', '/rpc/', '/rpc/users', '/rpc/:id']) {
      test('When one is at "$path" then the handler refuses it', () {
        expect(
          () => createRpcHttpHandler(
            procedures: RpcProcedureRegistry(const []),
            restRoutes: RestRouteRegistry([route(path)]),
          ),
          throwsArgumentError,
        );
      });
    }

    test('When one only starts with "/rpc" then the handler accepts it', () {
      expect(
        () => createRpcHttpHandler(
          procedures: RpcProcedureRegistry(const []),
          restRoutes: RestRouteRegistry([route('/rpcs')]),
        ),
        returnsNormally,
      );
    });
  });
}
