import 'package:dart_orpc_client/dart_orpc_client.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

const _ok = '{"data":{"ok":true}}';
const _unavailable = '{"error":{"code":"UNAVAILABLE","message":"Busy."}}';
const _limited =
    '{"error":{"code":"RESOURCE_EXHAUSTED","message":"Slow down."}}';
const _internal = '{"error":{"code":"INTERNAL_ERROR","message":"Boom."}}';

void main() {
  late List<http.Response Function()> answers;
  late int attempts;
  late RecordingDelay delay;

  setUp(() {
    attempts = 0;
    delay = RecordingDelay();
  });

  HttpRpcTransport transport(RpcRetryInterceptor retry) {
    final transport = HttpRpcTransport(
      baseUrl: 'http://localhost',
      client: MockClient((_) async {
        final answer = answers[attempts.clamp(0, answers.length - 1)];
        attempts++;
        return answer();
      }),
      interceptors: [retry],
    );
    addTearDown(transport.close);
    return transport;
  }

  const policy = RetryPolicy(
    maxAttempts: 3,
    initialDelay: Duration(milliseconds: 100),
    jitter: 0,
  );

  group('Given the default retry condition', () {
    test(
      'When the server is unavailable once Then the retry succeeds',
      () async {
        answers = [
          () => http.Response(_unavailable, 503),
          () => http.Response(_ok, 200),
        ];

        final result = await transport(
          RpcRetryInterceptor(policy: policy, delay: delay),
        ).send(const RpcRequest(method: 'todo.create'));

        expect(result, {'ok': true});
        expect(attempts, 2);
        expect(delay.waits, [const Duration(milliseconds: 100)]);
      },
    );

    test(
      'When a rate limit asks to wait Then Retry-After is honoured',
      () async {
        answers = [
          () => http.Response(_limited, 429, headers: {'retry-after': '2'}),
          () => http.Response(_ok, 200),
        ];

        await transport(RpcRetryInterceptor(policy: policy, delay: delay))
            .send(const RpcRequest(method: 'todo.create'));

        expect(delay.waits, [const Duration(seconds: 2)]);
      },
    );

    test('When the server keeps refusing Then the last answer is returned after maxAttempts', () async {
      answers = [() => http.Response(_unavailable, 503)];

      await expectLater(
        transport(RpcRetryInterceptor(policy: policy, delay: delay))
            .send(const RpcRequest(method: 'todo.create')),
        throwsA(
          isA<RpcException>().having(
            (error) => error.code,
            'code',
            RpcErrorCode.unavailable,
          ),
        ),
      );
      expect(attempts, 3);
      expect(delay.waits, [
        const Duration(milliseconds: 100),
        const Duration(milliseconds: 200),
      ]);
    });

    test(
      'When the server failed while running the call Then it is not retried',
      () async {
        answers = [() => http.Response(_internal, 500)];

        await expectLater(
          transport(RpcRetryInterceptor(policy: policy, delay: delay))
              .send(const RpcRequest(method: 'todo.create')),
          throwsA(isA<RpcException>()),
        );
        expect(attempts, 1);
      },
    );

    test('When the connection fails Then it is not retried', () async {
      answers = [() => throw http.ClientException('Connection reset')];

      await expectLater(
        transport(RpcRetryInterceptor(policy: policy, delay: delay))
            .send(const RpcRequest(method: 'todo.create')),
        throwsA(isA<RpcClientException>()),
      );
      expect(attempts, 1);
    });
  });

  group('Given a condition that also retries failed connections', () {
    bool retryReads(
      HttpRpcRequest request,
      HttpRpcResponse? response,
      Object? error,
    ) =>
        RpcRetryInterceptor.retryRefused(request, response, error) ||
        (error is RpcClientException &&
            error.kind == RpcClientErrorKind.connection &&
            request.rpcRequest.method.endsWith('.get'));

    test('When a read loses its connection once Then it is retried', () async {
      answers = [
        () => throw http.ClientException('Connection reset'),
        () => http.Response(_ok, 200),
      ];

      final result = await transport(
        RpcRetryInterceptor(policy: policy, delay: delay, retryIf: retryReads),
      ).send(const RpcRequest(method: 'todo.get'));

      expect(result, {'ok': true});
      expect(attempts, 2);
    });

    test('When a write loses its connection Then it is not retried', () async {
      answers = [() => throw http.ClientException('Connection reset')];

      await expectLater(
        transport(
          RpcRetryInterceptor(
            policy: policy,
            delay: delay,
            retryIf: retryReads,
          ),
        ).send(const RpcRequest(method: 'todo.create')),
        throwsA(isA<RpcClientException>()),
      );
      expect(attempts, 1);
    });
  });

  group('Given a condition that retries everything', () {
    test('When the call is cancelled Then it is not retried', () async {
      answers = [() => http.Response(_unavailable, 503)];
      final stop = RpcCancellationSource()..cancel();

      await expectLater(
        transport(
          RpcRetryInterceptor(
            policy: policy,
            delay: delay,
            retryIf: (_, _, _) => true,
          ),
        ).sendWithOptions(
          const RpcRequest(method: 'todo.get'),
          options: RpcCallOptions(cancellation: stop.signal),
        ),
        throwsA(
          isA<RpcException>().having(
            (error) => error.code,
            'code',
            RpcErrorCode.cancelled,
          ),
        ),
      );
      await pumpEventQueue();
      expect(attempts, lessThanOrEqualTo(1));
    });
  });
}
