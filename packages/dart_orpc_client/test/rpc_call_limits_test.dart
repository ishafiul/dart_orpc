import 'dart:async';
import 'dart:io';

import 'package:dart_orpc_client/dart_orpc_client.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:test/test.dart';

/// A transport without per-call options, like the WebSocket transport.
final class _PlainTransport implements RpcUnaryTransport, RpcStreamTransport {
  _PlainTransport({Future<Object?>? reply, Stream<Object?>? events})
    : _reply = reply,
      _events = events;

  final Future<Object?>? _reply;
  final Stream<Object?>? _events;

  @override
  Future<Object?> send(RpcRequest request) =>
      _reply ?? Completer<Object?>().future;

  @override
  Stream<Object?> subscribe(RpcRequest request) =>
      _events ?? const Stream.empty();
}

Matcher _throwsRpc(RpcErrorCode code) =>
    throwsA(isA<RpcException>().having((error) => error.code, 'code', code));

Future<Object?> _call(RpcUnaryTransport transport, RpcCallOptions options) =>
    RpcCaller(transport).call<Object?>(
      method: 'todo.list',
      options: options,
      decode: (json) => json,
    );

void main() {
  group('Given a unary call on a transport without per-call options', () {
    test(
      'When it takes longer than its timeout Then it is DEADLINE_EXCEEDED',
      () async {
        final watch = Stopwatch()..start();

        await expectLater(
          _call(
            _PlainTransport(),
            const RpcCallOptions(timeout: Duration(milliseconds: 50)),
          ),
          _throwsRpc(RpcErrorCode.deadlineExceeded),
        );
        expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
      },
    );

    test('When it finishes in time Then the result arrives', () async {
      expect(
        await _call(
          _PlainTransport(reply: Future.value({'ok': true})),
          const RpcCallOptions(timeout: Duration(seconds: 5)),
        ),
        {'ok': true},
      );
    });

    test('When it is cancelled Then it is CANCELLED', () async {
      final stop = RpcCancellationSource();
      final call = _call(
        _PlainTransport(),
        RpcCallOptions(cancellation: stop.signal),
      );

      stop.cancel();

      await expectLater(call, _throwsRpc(RpcErrorCode.cancelled));
    });

    test('When it was cancelled before it started Then it is CANCELLED', () {
      final stop = RpcCancellationSource()..cancel();

      expect(
        _call(
          _PlainTransport(reply: Future.value(1)),
          RpcCallOptions(cancellation: stop.signal),
        ),
        _throwsRpc(RpcErrorCode.cancelled),
      );
    });

    test('When it sets headers Then the transport is refused as before', () {
      expect(
        _call(
          _PlainTransport(reply: Future.value(1)),
          const RpcCallOptions(headers: {'x-a': '1'}),
        ),
        throwsA(isA<RpcClientConfigurationException>()),
      );
    });
  });

  group('Given a stream call with a cancellation', () {
    test('When it is cancelled Then the stream ends with CANCELLED and stops its source', () async {
      var sourceCancelled = false;
      final source = StreamController<Object?>(
        onCancel: () => sourceCancelled = true,
      );
      final stop = RpcCancellationSource();
      final received = <Object?>[];
      final done = Completer<Object>();
      RpcStreamCaller(_PlainTransport(events: source.stream))
          .call<Object?>(
            method: 'todo.watch',
            options: RpcCallOptions(cancellation: stop.signal),
            decode: (json) => json,
          )
          .listen(received.add, onError: done.complete);

      source.add(1);
      await pumpEventQueue();
      stop.cancel();

      expect(await done.future, isA<RpcException>());
      await pumpEventQueue();
      expect(received, [1]);
      expect(sourceCancelled, isTrue);
    });

    test('When it is cancelled while its listener is paused Then its source stops at once', () async {
      var sourceCancelled = false;
      final source = StreamController<Object?>(
        onCancel: () => sourceCancelled = true,
      );
      final stop = RpcCancellationSource();
      final done = Completer<Object>();
      final subscription =
          RpcStreamCaller(_PlainTransport(events: source.stream))
              .call<Object?>(
                method: 'todo.watch',
                options: RpcCallOptions(cancellation: stop.signal),
                decode: (json) => json,
              )
              .listen(null, onError: done.complete);
      await pumpEventQueue();

      subscription.pause();
      stop.cancel();
      await pumpEventQueue();

      expect(sourceCancelled, isTrue);
      expect(done.isCompleted, isFalse);
      subscription.resume();
      expect(await done.future, isA<RpcException>());
    });

    test(
      'When its source fails to stop Then the stream still ends with CANCELLED',
      () async {
        final source = StreamController<Object?>(
          onCancel: () => Future<void>.error(StateError('socket is gone')),
        );
        final stop = RpcCancellationSource();
        final events = RpcStreamCaller(_PlainTransport(events: source.stream))
            .call<Object?>(
              method: 'todo.watch',
              options: RpcCallOptions(cancellation: stop.signal),
              decode: (json) => json,
            );
        final ended = expectLater(
          events,
          emitsInOrder([emitsError(isA<RpcException>()), emitsDone]),
        );
        await pumpEventQueue();

        stop.cancel();

        await ended;
      },
    );
  });

  group('Given HttpRpcTransport and a server that never answers', () {
    late ServerSocket server;
    late Completer<void> requestClosed;

    setUp(() async {
      requestClosed = Completer<void>();
      server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      // Reads the request and never answers; the client must give up and
      // close the connection.
      server.listen((socket) {
        socket.listen(
          (_) {},
          onDone: () {
            if (!requestClosed.isCompleted) requestClosed.complete();
          },
          onError: (_) {},
        );
      });
    });

    tearDown(() => server.close());

    HttpRpcTransport transport() {
      final transport = HttpRpcTransport(
        baseUrl: 'http://${server.address.address}:${server.port}',
      );
      addTearDown(transport.close);
      return transport;
    }

    test('When the timeout passes Then the request is aborted with DEADLINE_EXCEEDED', () async {
      await expectLater(
        _call(
          transport(),
          const RpcCallOptions(timeout: Duration(milliseconds: 100)),
        ),
        _throwsRpc(RpcErrorCode.deadlineExceeded),
      );
      await requestClosed.future.timeout(const Duration(seconds: 5));
    });

    test(
      'When the call is cancelled Then the request is aborted with CANCELLED',
      () async {
        final stop = RpcCancellationSource();
        final call = transport().sendWithOptions(
          const RpcRequest(method: 'todo.list'),
          options: RpcCallOptions(cancellation: stop.signal),
        );
        await Future<void>.delayed(const Duration(milliseconds: 100));

        stop.cancel();

        await expectLater(call, _throwsRpc(RpcErrorCode.cancelled));
        await requestClosed.future.timeout(const Duration(seconds: 5));
      },
    );
  });
}
