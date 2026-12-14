import 'dart:io';

import 'package:dart_orpc_client/dart_orpc_client.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

Matcher _clientError(RpcClientErrorKind kind, {int? statusCode}) => throwsA(
  isA<RpcClientException>()
      .having((error) => error.kind, 'kind', kind)
      .having((error) => error.statusCode, 'statusCode', statusCode),
);

HttpRpcTransport _answering(String body, {int status = 200}) {
  final transport = HttpRpcTransport(
    baseUrl: 'http://localhost',
    client: MockClient((_) async => http.Response(body, status)),
  );
  addTearDown(transport.close);
  return transport;
}

const _request = RpcRequest(method: 'todo.list');

void main() {
  group('Given HttpRpcTransport', () {
    test(
      'When the server cannot be reached Then the kind is connection',
      () async {
        final unused = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        final port = unused.port;
        await unused.close();
        final transport = HttpRpcTransport(baseUrl: 'http://127.0.0.1:$port');
        addTearDown(transport.close);

        await expectLater(
          transport.send(_request),
          throwsA(
            isA<RpcClientException>()
                .having((e) => e.kind, 'kind', RpcClientErrorKind.connection)
                .having((e) => e.cause, 'cause', isNotNull),
          ),
        );
      },
    );

    test('When the request cannot be encoded Then the kind is encoding', () {
      expect(
        _answering('{}').send(RpcRequest(method: 'todo.add', input: Object())),
        _clientError(RpcClientErrorKind.encoding),
      );
    });

    for (final (name, body, status) in [
      ('an empty body', '', 200),
      ('a body that is not JSON', '{', 200),
      (
        'a malformed error code',
        '{"error":{"code":"not a code","message":"x"}}',
        400,
      ),
      ('an HTTP error without an RPC error', '{"oops":true}', 502),
      ('no data field', '{"result":1}', 200),
    ]) {
      test(
        'When the server answers with $name Then the kind is invalidResponse with its status',
        () {
          expect(
            _answering(body, status: status).send(_request),
            _clientError(
              RpcClientErrorKind.invalidResponse,
              statusCode: status,
            ),
          );
        },
      );
    }

    test('When the server answers with an RPC error Then it is an RpcException, not a client error', () {
      expect(
        _answering(
          '{"error":{"code":"NOT_FOUND","message":"No todo."}}',
          status: 404,
        ).send(_request),
        throwsA(isA<RpcException>()),
      );
    });
  });

  group('Given RpcCaller', () {
    test('When the result does not decode Then the kind is decoding', () {
      expect(
        RpcCaller(_answering('{"data":"text"}'))
            .call<int>(method: 'todo.count', decode: (json) => json! as int),
        _clientError(RpcClientErrorKind.decoding),
      );
    });
  });

  group('Given RpcClientException made without a kind', () {
    test('When read Then its kind is unknown', () {
      const error = RpcClientException('legacy');

      expect(error.kind, RpcClientErrorKind.unknown);
      expect(error.cause, isNull);
      expect(error.statusCode, isNull);
    });

    test('When it is a configuration error Then its kind says so', () {
      expect(
        RpcClientConfigurationException.missingUnary('todo.list').kind,
        RpcClientErrorKind.configuration,
      );
    });
  });
}
