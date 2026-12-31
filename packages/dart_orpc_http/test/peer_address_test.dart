import 'dart:convert';
import 'dart:io';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:test/test.dart';

void main() {
  group('Given a server', () {
    late RpcHttpServer server;

    Future<void> start([List<RpcHttpMiddleware> middleware = const []]) async {
      server = await RpcHttpApp(
        procedures: RpcProcedureRegistry([
          _procedure('peer.get', (context) => context.peerAddress),
          _procedure(
            'peer.refused',
            (_) => throw RpcException.resourceExhausted(
              'Later.',
              retryAfter: const Duration(milliseconds: 2100),
            ),
          ),
        ]),
        middleware: middleware,
      ).listen(0, hostname: InternetAddress.loopbackIPv4.address);
      addTearDown(() => server.close(force: true));
    }

    Future<(HttpClientResponse, Object?)> call(String method) async {
      final client = HttpClient();
      addTearDown(() => client.close(force: true));
      final request = await client.postUrl(
        Uri.parse('http://${server.address.address}:${server.port}/rpc'),
      );
      request.headers
        ..contentType = ContentType.json
        ..set('x-client', '203.0.113.7');
      request.write(jsonEncode({'method': method}));
      final response = await request.close();
      return (response, jsonDecode(await utf8.decodeStream(response)));
    }

    test('When a procedure asks for the peer Then it gets the address of the connection', () async {
      await start();

      expect((await call('peer.get')).$2, {'data': '127.0.0.1'});
    });

    test('When middleware binds the client a proxy names Then procedures get that address', () async {
      await start([
        (next) =>
            (request) => next(
              request.copyWith(
                bindings: request.bindings.withValue(
                  rpcPeerKey,
                  RpcPeer(request.headers['x-client']!),
                ),
              ),
            ),
      ]);

      expect((await call('peer.get')).$2, {'data': '203.0.113.7'});
    });

    test(
      'When an error says when to try again Then the answer has Retry-After',
      () async {
        await start();

        final (response, body) = await call('peer.refused');

        expect(response.statusCode, HttpStatus.tooManyRequests);
        expect(response.headers.value('retry-after'), '3');
        expect(body, {
          'error': {
            'code': 'RESOURCE_EXHAUSTED',
            'message': 'Later.',
            'details': {'retryAfterSeconds': 3},
          },
        });
      },
    );
  });
}

RpcProcedure<Object?, Object?> _procedure(
  String method,
  Object? Function(RpcContext context) handler,
) => RpcProcedure(
  method: method,
  metadata: ProcedureMetadata(
    rpcMethod: method,
    controllerNamespace: 'peer',
    methodName: method.split('.').last,
    outputTypeCode: 'String',
  ),
  decodeInput: (value) => value,
  encodeOutput: (output) => output,
  handler: (context, _) => handler(context),
);
