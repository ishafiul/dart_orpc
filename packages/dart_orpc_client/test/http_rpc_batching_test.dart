import 'dart:async';
import 'dart:convert';

import 'package:dart_orpc_client/dart_orpc_client.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

import 'utils/http_rpc_test_utils.dart';

final class _TagInterceptor extends RpcInterceptor {
  final List<int> statuses = [];

  @override
  Future<HttpRpcResponse> onResponse(HttpRpcResponse response) async {
    statuses.add(response.statusCode);
    return response;
  }
}

void main() {
  group('Given an HttpRpcTransport that batches', () {
    late List<Object?> bodies;
    late Future<http.Response> Function(http.Request request) respond;

    /// Answers every call with its input, or a 418 for `tea`.
    Object answer(Object? call) => switch (call) {
      {'method': 'tea'} => {
        'status': 418,
        'error': {'code': 'TEAPOT', 'message': 'No coffee.'},
      },
      {'input': final input} => {'data': input},
      _ => throw StateError('Unexpected call: $call'),
    };

    setUp(() {
      bodies = [];
      respond = (request) async {
        final body = jsonDecode(request.body);
        return rpcJsonResponse(
          body is List<Object?> ? body.map(answer).toList() : answer(body),
        );
      };
    });

    HttpRpcTransport transport({
      int maxSize = 20,
      List<RpcInterceptorCore> interceptors = const [],
    }) => HttpRpcTransport(
      baseUrl: rpcTestBaseUrl,
      batching: RpcBatchOptions(maxSize: maxSize),
      interceptors: interceptors,
      bearerTokenProvider: () async => 'token',
      client: MockClient((request) {
        bodies.add(jsonDecode(request.body));
        return respond(request);
      }),
    );

    RpcRequest echo(Object? input) => RpcRequest(method: 'echo', input: input);

    test('When calls start together then they share one request', () async {
      final http = transport();

      final results = await Future.wait([
        http.send(echo(1)),
        http.send(echo('é')),
        http.send(echo(null)),
      ]);

      expect(results, [1, 'é', null]);
      expect(bodies, [
        [
          {'method': 'echo', 'input': 1},
          {'method': 'echo', 'input': 'é'},
          {'method': 'echo', 'input': null},
        ],
      ]);
    });

    test('When a call is alone then it is sent as a plain envelope', () async {
      expect(await transport().send(echo(1)), 1);
      expect(bodies, [
        {'method': 'echo', 'input': 1},
      ]);
    });

    test('When one call fails then it alone throws, with its status', () async {
      final tags = _TagInterceptor();
      final http = transport(interceptors: [tags]);

      final ok = http.send(echo(1));
      final failed = http.send(const RpcRequest(method: 'tea'));

      await expectLater(
        failed,
        throwsA(
          isA<RpcException>()
              .having((e) => e.code.wireName, 'code', 'TEAPOT')
              .having((e) => e.code.statusCode, 'status', 418),
        ),
      );
      expect(await ok, 1);
      expect(tags.statuses, unorderedEquals([200, 418]));
    });

    test('When there are more calls than fit then they are split', () async {
      final http = transport(maxSize: 2);

      final results = await Future.wait([
        for (var i = 0; i < 5; i++) http.send(echo(i)),
      ]);

      expect(results, [0, 1, 2, 3, 4]);
      expect(bodies, hasLength(3));
    });

    test('When headers differ then the calls are sent apart', () async {
      final http = transport();

      await Future.wait([
        http.send(echo(1)),
        http.sendWithOptions(
          echo(2),
          options: const RpcCallOptions(bearerToken: 'other'),
        ),
      ]);

      expect(bodies, hasLength(2));
    });

    test('When the server refuses the request then every call fails', () async {
      respond = (_) async => rpcJsonResponse({
        'error': {'code': 'TOO_MANY_REQUESTS', 'message': 'Slow down.'},
      }, statusCode: 429);
      final http = transport();

      final calls = [http.send(echo(1)), http.send(echo(2))];

      await Future.wait([
        for (final call in calls)
          expectLater(call, throwsA(isA<RpcException>())),
      ]);
    });

    test(
      'When the answers do not match the calls then every call fails',
      () async {
        respond = (_) async => rpcJsonResponse([
          {'data': 1},
        ]);
        final http = transport();

        final calls = [http.send(echo(1)), http.send(echo(2))];

        await Future.wait([
          for (final call in calls)
            expectLater(
              call,
              throwsA(
                isA<RpcClientException>().having(
                  (e) => e.kind,
                  'kind',
                  RpcClientErrorKind.invalidResponse,
                ),
              ),
            ),
        ]);
      },
    );

    test('When the connection fails then every call fails', () async {
      respond = (_) async => throw http.ClientException('offline');
      final rpc = transport();

      final calls = [rpc.send(echo(1)), rpc.send(echo(2))];

      await Future.wait([
        for (final call in calls)
          expectLater(call, throwsA(isA<RpcClientException>())),
      ]);
    });

    test('When one call times out then the others still answer', () async {
      final release = Completer<void>();
      final answerNow = respond;
      respond = (request) async {
        await release.future;
        return answerNow(request);
      };
      final http = transport();

      final slow = http.sendWithOptions(
        echo(1),
        options: const RpcCallOptions(timeout: Duration(milliseconds: 20)),
      );
      final other = http.send(echo(2));

      await expectLater(
        slow,
        throwsA(
          isA<RpcException>().having(
            (e) => e.code,
            'code',
            RpcErrorCode.deadlineExceeded,
          ),
        ),
      );
      release.complete();
      expect(await other, 2);
    });

    test('When every call is cancelled then the request is aborted', () async {
      final aborted = Completer<void>();
      final sent = Completer<void>();
      final rpc = HttpRpcTransport(
        baseUrl: rpcTestBaseUrl,
        batching: const RpcBatchOptions(),
        client: MockClient.streaming((request, _) async {
          sent.complete();
          final trigger = (request as http.Abortable).abortTrigger!;
          await trigger;
          aborted.complete();
          throw http.RequestAbortedException(request.url);
        }),
      );
      final stop = RpcCancellationSource();
      final options = RpcCallOptions(cancellation: stop.signal);

      final calls = [
        rpc.sendWithOptions(echo(1), options: options),
        rpc.sendWithOptions(echo(2), options: options),
      ];
      final failures = Future.wait([
        for (final call in calls)
          expectLater(call, throwsA(isA<RpcException>())),
      ]);
      await sent.future;
      stop.cancel();

      await failures;
      await aborted.future.timeout(const Duration(seconds: 5));
    });
  });
}
