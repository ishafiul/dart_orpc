import 'dart:async';
import 'dart:convert';

import 'package:dart_orpc_client/dart_orpc_client.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

import 'utils/http_rpc_test_utils.dart';

const _request = RpcRequest(method: 'feed.watch');
const _complete = 'event: dart-orpc-complete\ndata: {}\n\n';

final _connectionError = throwsA(
  isA<RpcClientException>().having(
    (error) => error.kind,
    'kind',
    RpcClientErrorKind.connection,
  ),
);

/// What the server does with one request: a response, or a failure to
/// connect.
typedef _Answer = FutureOr<http.StreamedResponse> Function();

_Answer _events(List<String> chunks, {bool breaks = false}) => () {
  Stream<List<int>> body() async* {
    yield* Stream.fromIterable(chunks.map(utf8.encode));
    if (breaks) throw http.ClientException('Connection reset.');
  }

  return http.StreamedResponse(
    body(),
    200,
    headers: {'content-type': 'text/event-stream'},
  );
};

_Answer _refusal(int status, String code) =>
    () => http.StreamedResponse(
      Stream.value(
        utf8.encode('{"error":{"code":"$code","message":"Not now."}}'),
      ),
      status,
      headers: {'content-type': 'application/json'},
    );

Never _unreachable() => throw http.ClientException('Connection refused.');

void main() {
  group('Given an HTTP transport that reconnects streams', () {
    late RecordingDelay delay;
    late List<http.BaseRequest> requests;
    late int tokens;

    setUp(() {
      delay = RecordingDelay();
      requests = [];
      tokens = 0;
    });

    /// The events of a stream whose connections get [answers] in turn.
    Stream<Object?> watch(
      List<_Answer> answers, {
      int maxAttempts = 3,
      Duration stableAfter = const Duration(hours: 1),
    }) => HttpRpcTransport(
      baseUrl: rpcTestBaseUrl,
      bearerTokenProvider: () => 'token-${++tokens}',
      streamReconnect: HttpStreamReconnectPolicy(
        retry: RetryPolicy(maxAttempts: maxAttempts, jitter: 0),
        stableAfter: stableAfter,
        delay: delay,
      ),
      client: MockClient.streaming((request, body) async {
        await body.drain<void>();
        requests.add(request);
        return answers[requests.length - 1]();
      }),
    ).subscribe(_request);

    test('When a resumable stream loses its connection Then it resumes after '
        'the last event with a fresh token', () async {
      final events = await watch([
        _events(['id: 1\ndata: "a"\n\n', 'id: 2\ndata: "b"\n\nid: 3\nda']),
        _events(['id: 3\ndata: "c"\n\n'], breaks: true),
        _events([_complete]),
      ]).toList();

      expect(events, ['a', 'b', 'c']);
      expect(
        [for (final request in requests) request.headers['last-event-id']],
        [null, '2', '3'],
      );
      expect(requests.last.headers['authorization'], 'Bearer token-3');
      expect(delay.waits, hasLength(2));
    });

    test('When a stream lost its connection before any event Then it '
        'subscribes again', () async {
      final events = await watch([
        _unreachable,
        _refusal(503, 'UNAVAILABLE'),
        _events([': dart-orpc-ping\n\n']),
        _events(['data: 1\n\n', _complete]),
      ]).toList();

      expect(events, [1]);
      expect(delay.waits, const [
        Duration(milliseconds: 200),
        Duration(milliseconds: 400),
        Duration(milliseconds: 800),
      ]);
    });

    for (final (name, first) in [
      ('has no cursors', 'data: 1\n\n'),
      ('has a cursor no header can carry', 'id: \u4e00\ndata: 1\n\n'),
    ]) {
      test('When a stream that $name delivered an event Then it fails instead '
          'of repeating it', () async {
        await expectLater(
          watch([
            _events([first]),
          ]),
          emitsInOrder([1, emitsError(isA<RpcClientException>()), emitsDone]),
        );
        expect(requests, hasLength(1));
      });
    }

    test('When every attempt fails Then the stream fails with the last '
        'error', () async {
      await expectLater(
        watch(List.filled(4, _unreachable)).toList(),
        _connectionError,
      );
      expect(requests, hasLength(4));
    });

    test('When connections work in between Then the attempts start '
        'over', () async {
      final events = await watch(maxAttempts: 1, [
        for (var id = 1; id <= 4; id++) _events(['id: $id\ndata: $id\n\n']),
        _events([_complete]),
      ]).toList();

      expect(events, [1, 2, 3, 4]);
      expect(delay.waits, List.filled(4, const Duration(milliseconds: 200)));
    });

    test('When quiet connections stay open long enough Then the attempts '
        'start over', () async {
      final events = await watch(maxAttempts: 1, stableAfter: Duration.zero, [
        for (var i = 0; i < 4; i++) _events([': dart-orpc-ping\n\n']),
        _events([_complete]),
      ]).toList();

      expect(events, isEmpty);
      expect(requests, hasLength(5));
    });

    for (final (name, answer) in [
      (
        'an error event',
        _events([
          'event: dart-orpc-error\n'
              'data: {"error":{"code":"CONFLICT","message":"Too old."}}\n\n',
        ]),
      ),
      ('a refusal', _refusal(401, 'UNAUTHORIZED')),
    ]) {
      test('When the server ends the stream with $name Then it does not '
          'reconnect', () async {
        await expectLater(
          watch([answer]).toList(),
          throwsA(isA<RpcException>()),
        );
        expect(requests, hasLength(1));
      });
    }

    test('When the subscription is cancelled while it waits Then it sends '
        'nothing more', () async {
      final waiting = _WaitingDelay();
      final subscription = HttpRpcTransport(
        baseUrl: rpcTestBaseUrl,
        streamReconnect: HttpStreamReconnectPolicy(delay: waiting),
        client: MockClient.streaming((request, _) async {
          requests.add(request);
          _unreachable();
        }),
      ).subscribe(_request).listen(null);
      await waiting.started.future;

      await subscription.cancel();

      await waiting.cancelled.future.timeout(const Duration(seconds: 2));
      expect(requests, hasLength(1));
    });
  });
}

/// Waits until it is cancelled.
final class _WaitingDelay implements Delay {
  final started = Completer<void>();
  final cancelled = Completer<void>();

  @override
  Future<void> wait(
    Duration duration, {
    RpcCancellationSignal cancellation = RpcCancellationSignal.none,
  }) async {
    started.complete();
    await cancellation.cancelled;
    cancelled.complete();
    cancellation.throwIfCancelled();
  }
}
