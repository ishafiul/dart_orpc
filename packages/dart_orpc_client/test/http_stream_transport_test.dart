import 'dart:async';
import 'dart:convert';

import 'package:dart_orpc_client/dart_orpc_client.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

import 'utils/http_rpc_test_utils.dart';

/// A transport whose server answers every request with [chunks].
HttpRpcTransport _streaming(
  List<String> chunks, {
  int statusCode = 200,
  String contentType = 'text/event-stream; charset=utf-8',
  void Function(http.BaseRequest request, String body)? onRequest,
}) {
  return HttpRpcTransport(
    baseUrl: rpcTestBaseUrl,
    bearerTokenProvider: () => 'token',
    client: MockClient.streaming((request, body) async {
      onRequest?.call(request, await body.bytesToString());
      return http.StreamedResponse(
        Stream.fromIterable(chunks.map(utf8.encode)),
        statusCode,
        headers: {'content-type': contentType},
      );
    }),
  );
}

const _request = RpcRequest(method: 'chat.send', input: {'text': 'hi'});

void main() {
  group('Given an HttpRpcTransport subscribing to a server stream', () {
    test('When the server streams events Then it sends the RPC envelope, asks '
        'for SSE and emits each event in order', () async {
      late http.BaseRequest sent;
      late String sentBody;
      final transport = _streaming(
        [
          'data: {"a":1}\n\n: dart-orpc-ping\n\nda',
          'ta: {"b":\n',
          'data: 2}\n\r\n',
          'event: dart-orpc-complete\ndata: {}\n\n',
        ],
        onRequest: (request, body) {
          sent = request;
          sentBody = body;
        },
      );

      final events = await transport.subscribe(_request).toList();

      expect(events, [
        {'a': 1},
        {'b': 2},
      ]);
      expect(sent.method, 'POST');
      expect(sent.url.toString(), rpcTestEndpoint);
      expect(sent.headers['accept'], 'text/event-stream');
      expect(sent.headers['authorization'], 'Bearer token');
      expect(jsonDecode(sentBody), {
        'method': 'chat.send',
        'input': {'text': 'hi'},
      });
    });

    test('When the server sends an error event Then the stream ends with that '
        'RpcException', () async {
      final transport = _streaming([
        'data: 1\n\n',
        'event: dart-orpc-error\n'
            'data: {"error":{"code":"CONFLICT","message":"Busy.",'
            '"details":{"retry":true}}}\n\n',
      ]);
      final events = <Object?>[];

      final done = transport
          .subscribe(_request)
          .listen(events.add)
          .asFuture<void>();

      await expectLater(
        done,
        throwsA(
          isA<RpcException>()
              .having((e) => e.code, 'code', RpcErrorCode.conflict)
              .having((e) => e.message, 'message', 'Busy.')
              .having((e) => e.details, 'details', {'retry': true}),
        ),
      );
      expect(events, [1]);
    });

    test(
      'When the server refuses with a JSON error Then that error is thrown',
      () async {
        final transport = _streaming(
          ['{"error":{"code":"UNAUTHORIZED","message":"Sign in."}}'],
          statusCode: 401,
          contentType: 'application/json',
        );

        await expectLater(
          transport.subscribe(_request).toList(),
          throwsA(
            isA<RpcException>().having(
              (e) => e.code,
              'code',
              RpcErrorCode.unauthorized,
            ),
          ),
        );
      },
    );

    test('When the server answers without streaming Then it fails as an '
        'invalid response', () async {
      final transport = _streaming([
        '{"data":1}',
      ], contentType: 'application/json');

      await expectLater(
        transport.subscribe(_request).toList(),
        throwsA(
          isA<RpcClientException>().having(
            (e) => e.kind,
            'kind',
            RpcClientErrorKind.invalidResponse,
          ),
        ),
      );
    });

    test('When the connection ends before the server completes Then it fails '
        'as a connection error', () async {
      final transport = _streaming(['data: 1\n\n']);

      await expectLater(
        transport.subscribe(_request).toList(),
        throwsA(
          isA<RpcClientException>().having(
            (e) => e.kind,
            'kind',
            RpcClientErrorKind.connection,
          ),
        ),
      );
    });

    test(
      'When an event is not JSON Then it fails as an invalid response',
      () async {
        final transport = _streaming(['data: nope\n\n']);

        await expectLater(
          transport.subscribe(_request).toList(),
          throwsA(
            isA<RpcClientException>().having(
              (e) => e.kind,
              'kind',
              RpcClientErrorKind.invalidResponse,
            ),
          ),
        );
      },
    );

    test('When the call is cancelled Then the request is aborted', () async {
      final aborted = Completer<void>();
      final body = StreamController<List<int>>();
      final transport = HttpRpcTransport(
        baseUrl: rpcTestBaseUrl,
        client: MockClient.streaming((request, _) async {
          if (request is http.Abortable) {
            unawaited(request.abortTrigger!.then((_) => aborted.complete()));
          }
          body.add(utf8.encode('data: 1\n\n'));
          return http.StreamedResponse(
            body.stream,
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }),
      );
      final stop = RpcCancellationSource();

      final call = RpcStreamCaller(transport).call<Object?>(
        method: 'chat.send',
        options: RpcCallOptions(cancellation: stop.signal),
        decode: (json) => json,
      );
      final first = Completer<void>();
      final done = call.listen((_) => first.complete()).asFuture<void>();
      await first.future;
      stop.cancel();

      await expectLater(done, throwsA(isA<RpcException>()));
      await aborted.future.timeout(const Duration(seconds: 2));
      await body.close();
    });
  });
}
