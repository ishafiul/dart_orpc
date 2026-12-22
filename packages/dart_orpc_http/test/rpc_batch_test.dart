import 'dart:convert';
import 'dart:io';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:test/test.dart';

const _teapot = RpcErrorCode('TEAPOT', 418);

void main() {
  RpcUnaryProcedure<Object?, Object?> procedure(
    String name,
    Future<Object?> Function(RpcContext context, Object? input) handler,
  ) => RpcUnaryProcedure<Object?, Object?>(
    method: 'user.$name',
    metadata: ProcedureMetadata(
      rpcMethod: 'user.$name',
      controllerNamespace: 'user',
      methodName: name,
      outputTypeCode: 'Object?',
    ),
    decodeInput: (rawInput) => rawInput,
    encodeOutput: (output) => output,
    handler: handler,
  );

  final procedures = RpcProcedureRegistry([
    procedure('echo', (context, input) async {
      if (input is! int) return input;
      context.binding(rpcHttpResponseKey)
        ?..headers['x-echo-$input'] = 'yes'
        ..cookies.add(Cookie('c$input', '1'));
      return input;
    }),
    procedure(
      'brew',
      (_, _) async =>
          throw const RpcException(code: _teapot, message: 'No coffee.'),
    ),
    procedure('crash', (_, _) async => throw StateError('secret')),
    procedure('unencodable', (_, _) async => Object()),
  ]);

  for (final encodeJsonToBytes in [true, false]) {
    group('Given a server that takes batches of 3 '
        '(bytes: $encodeJsonToBytes)', () {
      late List<Object> reported;
      late RpcHttpHandler handler;

      setUp(() {
        reported = [];
        handler = createRpcHttpHandler(
          procedures: procedures,
          maxRpcBatchSize: 3,
          encodeJsonToBytes: encodeJsonToBytes,
        );
      });

      Future<(RpcHttpResponse, Object?)> post(
        Object? body, {
        String path = '/rpc',
      }) async {
        final response = await handler(
          RpcHttpRequest(
            method: 'POST',
            path: path,
            body: jsonEncode(body),
            headers: const {'content-type': 'application/json'},
            onError: (error, _) => reported.add(error),
          ),
        );
        final answer = response.body;
        return (
          response,
          jsonDecode(answer is List<int> ? utf8.decode(answer) : '$answer'),
        );
      }

      test('When every call succeeds then the answers keep the order, headers '
          'and cookies', () async {
        final (response, body) = await post([
          {'method': 'user.echo', 'input': 1},
          {'method': 'user.echo', 'input': 'é'},
          {'method': 'user.echo', 'input': 2},
        ]);

        expect(response.statusCode, HttpStatus.ok);
        expect(body, [
          {'data': 1},
          {'data': 'é'},
          {'data': 2},
        ]);
        expect(response.headers, containsPair('x-echo-1', 'yes'));
        expect(response.headers, containsPair('x-echo-2', 'yes'));
        expect(response.cookies.map((cookie) => cookie.name), ['c1', 'c2']);
      });

      test(
        'When some calls fail then each fails alone with its status',
        () async {
          final (response, body) = await post([
            {'method': 'user.brew'},
            {'method': 'user.echo', 'input': 2},
            {'method': 'user.crash'},
          ]);

          expect(response.statusCode, HttpStatus.ok);
          final [brew, echo, crash] = body! as List<Object?>;
          expect(brew, {
            'status': 418,
            'error': {'code': 'TEAPOT', 'message': 'No coffee.'},
          });
          expect(echo, {'data': 2});
          expect(crash, containsPair('status', 500));
          expect('$crash', isNot(contains('secret')));
          expect(reported, hasLength(2));
        },
      );

      test('When a call is malformed, unknown or has output that is not JSON '
          'then the others still answer', () async {
        final (_, malformed) = await post([
          7,
          {'method': 'user.nope'},
          {'method': 'user.echo', 'input': 3},
        ]);
        final (_, unencodable) = await post([
          {'method': 'user.unencodable'},
          {'method': 'user.echo', 'input': 3},
        ]);

        final [first, second, third] = malformed! as List<Object?>;
        expect(first, containsPair('status', 400));
        expect(second, containsPair('status', 404));
        expect(third, {'data': 3});
        final [bad, good] = unencodable! as List<Object?>;
        expect(bad, containsPair('status', 500));
        expect(good, {'data': 3});
      });

      test('When the batch is empty or too large then it is refused as a '
          'whole', () async {
        for (final size in [0, 4]) {
          final (response, body) = await post([
            for (var i = 0; i < size; i++) {'method': 'user.echo', 'input': i},
          ]);

          expect(response.statusCode, HttpStatus.badRequest);
          expect((body! as Map)['error'], containsPair('code', 'BAD_REQUEST'));
        }
      });

      test(
        'When a list is posted to /rpc/{method} then it is the input',
        () async {
          final (_, body) = await post([1, 2], path: '/rpc/user.echo');

          expect(body, {
            'data': [1, 2],
          });
        },
      );
    });
  }

  test('Given no batch size When a batch is sent then it is refused', () async {
    final response = await createRpcHttpHandler(procedures: procedures)(
      RpcHttpRequest(
        method: 'POST',
        path: '/rpc',
        body: '[{"method":"user.echo"}]',
        headers: const {'content-type': 'application/json'},
      ),
    );

    expect(response.statusCode, HttpStatus.badRequest);
    expect(response.body, contains('not enabled'));
  });

  test('Given a batch size below 1 When the app is built then it throws', () {
    expect(
      () => RpcHttpApp(
        procedures: procedures,
        serverOptions: const RpcHttpServerOptions(maxRpcBatchSize: 0),
      ),
      throwsArgumentError,
    );
  });
}
