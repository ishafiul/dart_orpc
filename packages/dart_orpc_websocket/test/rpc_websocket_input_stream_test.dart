import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dart_orpc_client/dart_orpc_client.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:dart_orpc_websocket/dart_orpc_websocket.dart';
import 'package:test/test.dart';

const _codec = RpcWebSocketFrameCodec();

void main() {
  group('Given client-stream and bidirectional procedures over WebSocket', () {
    late RpcHttpServer server;
    late WebSocket socket;
    late StreamIterator<Object?> frames;
    late Completer<void> releaseSlowReader;

    setUp(() async {
      releaseSlowReader = Completer<void>();
      final procedures = RpcProcedureRegistry([
        _clientStream('math.sum', (_, inputs) async {
          var total = 0;
          await for (final input in inputs) {
            total += input['n']! as int;
          }
          return {'total': total};
        }),
        _bidi('chat.echo', (_, inputs) => inputs),
        _bidi(
          'chat.slow',
          (_, inputs) => inputs.asyncMap((input) async {
            await releaseSlowReader.future;
            return input;
          }),
        ),
        _stream('feed.watch'),
        _bidi('chat.open', (_, inputs) {
          final reading = inputs.listen(null);
          return StreamController<JsonObject>(onCancel: reading.cancel).stream;
        }),
        _bidi('chat.guarded', (_, inputs) => inputs, guards: [_DenyGuard()]),
      ]);
      server = await RpcHttpApp(
        procedures: procedures,
        upgradeHandlers: [
          RpcWebSocketUpgradeHandler(
            procedures: procedures,
            options: const RpcWebSocketServerOptions(inputWindow: 4),
          ),
        ],
      ).listen(0, hostname: InternetAddress.loopbackIPv4.address);
      socket = await WebSocket.connect(
        'ws://${server.address.address}:${server.port}/rpc/ws',
        protocols: const [rpcWebSocketSubprotocol],
      );
      frames = StreamIterator(socket);
    });

    tearDown(() async {
      if (!releaseSlowReader.isCompleted) releaseSlowReader.complete();
      await socket.close();
      await server.close(force: true);
    });

    Future<RpcWebSocketFrame> nextFrame() async {
      expect(await frames.moveNext(), isTrue);
      return _codec.decode(frames.current);
    }

    void sendFrame(RpcWebSocketFrame frame) => socket.add(_codec.encode(frame));

    void call(String method, RpcWebSocketCallKind kind, {String id = '1'}) =>
        sendFrame(RpcWebSocketCallFrame(id: id, kind: kind, method: method));

    Future<RpcWebSocketErrorFrame> nextError() async =>
        await nextFrame() as RpcWebSocketErrorFrame;

    test('When JSON is nested too deep then only its call fails', () async {
      Object? tooDeep = 1;
      for (var depth = 0; depth < maxJsonNestingDepth; depth++) {
        tooDeep = [tooDeep];
      }
      final isTooDeep = isA<RpcWebSocketErrorFrame>()
          .having((frame) => frame.error.code, 'code', 'BAD_REQUEST')
          .having(
            (frame) => frame.error.message,
            'message',
            jsonNestedTooDeepMessage,
          );

      call('chat.echo', RpcWebSocketCallKind.bidiStream);
      expect(await nextFrame(), isA<RpcWebSocketPullFrame>());
      sendFrame(
        RpcWebSocketCallFrame(
          id: '2',
          kind: RpcWebSocketCallKind.stream,
          method: 'feed.watch',
          input: tooDeep,
        ),
      );
      expect(await nextFrame(), isTooDeep.having((f) => f.id, 'id', '2'));
      sendFrame(RpcWebSocketSendFrame(id: '1', data: tooDeep));
      expect(await nextFrame(), isTooDeep.having((f) => f.id, 'id', '1'));

      call('math.sum', RpcWebSocketCallKind.clientStream, id: '3');
      expect(await nextFrame(), isA<RpcWebSocketPullFrame>());
    });

    test(
      'When a client stream is called then the server grants its input window',
      () async {
        call('math.sum', RpcWebSocketCallKind.clientStream);

        expect(
          (await nextFrame()).toJson(),
          const RpcWebSocketPullFrame(id: '1', count: 4).toJson(),
        );
      },
    );

    test(
      'When a client stream sends inputs and ends then one result comes back',
      () async {
        call('math.sum', RpcWebSocketCallKind.clientStream);
        await nextFrame();

        for (final n in [1, 2, 3]) {
          sendFrame(RpcWebSocketSendFrame(id: '1', data: {'n': n}));
        }
        sendFrame(const RpcWebSocketEndFrame('1'));

        var frame = await nextFrame();
        while (frame is RpcWebSocketPullFrame) {
          frame = await nextFrame();
        }
        expect(frame, isA<RpcWebSocketResultFrame>());
        expect((frame as RpcWebSocketResultFrame).data, {'total': 6});
      },
    );

    test('When a bidirectional call sends inputs then outputs stream back and complete', () async {
      call('chat.echo', RpcWebSocketCallKind.bidiStream);
      await nextFrame();

      sendFrame(const RpcWebSocketSendFrame(id: '1', data: {'n': 1}));
      final echoed = await nextFrame() as RpcWebSocketNextFrame;
      sendFrame(const RpcWebSocketEndFrame('1'));

      expect(echoed.data, {'n': 1});
      expect(await nextFrame(), isA<RpcWebSocketCompleteFrame>());
    });

    test(
      'When the handler reads half the window then the server grants more',
      () async {
        call('chat.echo', RpcWebSocketCallKind.bidiStream);
        await nextFrame();

        sendFrame(const RpcWebSocketSendFrame(id: '1', data: {'n': 1}));
        sendFrame(const RpcWebSocketSendFrame(id: '1', data: {'n': 2}));
        final received = [
          await nextFrame(),
          await nextFrame(),
          await nextFrame(),
        ];

        expect(
          received.map((frame) => frame.toJson()),
          containsAll([
            const RpcWebSocketPullFrame(id: '1', count: 2).toJson(),
            const RpcWebSocketNextFrame(id: '1', data: {'n': 1}).toJson(),
            const RpcWebSocketNextFrame(id: '1', data: {'n': 2}).toJson(),
          ]),
        );
      },
    );

    test('When a client sends more inputs than granted then the call fails as resource exhausted', () async {
      call('chat.slow', RpcWebSocketCallKind.bidiStream);
      await nextFrame();

      for (var n = 0; n < 5; n++) {
        sendFrame(RpcWebSocketSendFrame(id: '1', data: {'n': n}));
      }

      final error = await nextError();
      expect(error.error.code, RpcErrorCode.resourceExhausted.wireName);
    });

    test(
      'When a client sends after ending then the call fails as a bad request',
      () async {
        call('chat.open', RpcWebSocketCallKind.bidiStream);
        await nextFrame();

        sendFrame(const RpcWebSocketEndFrame('1'));
        sendFrame(const RpcWebSocketSendFrame(id: '1', data: {'n': 1}));

        final error = await nextError();
        expect(error.error.code, RpcErrorCode.badRequest.wireName);
        expect(error.error.message, contains('after its end'));
      },
    );

    test(
      'When a client ends twice then the call fails as a bad request',
      () async {
        call('chat.open', RpcWebSocketCallKind.bidiStream);
        await nextFrame();

        sendFrame(const RpcWebSocketEndFrame('1'));
        sendFrame(const RpcWebSocketEndFrame('1'));

        final error = await nextError();
        expect(error.error.code, RpcErrorCode.badRequest.wireName);
      },
    );

    test('When a client sends inputs to a server stream then the call fails as a bad request', () async {
      releaseSlowReader.complete();
      call('feed.watch', RpcWebSocketCallKind.stream);
      sendFrame(const RpcWebSocketSendFrame(id: '1', data: {'n': 1}));

      final error = await nextError();
      expect(error.error.code, RpcErrorCode.badRequest.wireName);
      expect(error.error.message, contains('does not take streamed inputs'));
    });

    test(
      'When the guards reject the call then no inputs are granted',
      () async {
        call('chat.guarded', RpcWebSocketCallKind.bidiStream);

        final error = await nextError();
        expect(error.error.code, RpcErrorCode.forbidden.wireName);
      },
    );

    test(
      'When the call kind does not match the procedure then it is rejected',
      () async {
        call('math.sum', RpcWebSocketCallKind.bidiStream);

        final error = await nextError();
        expect(error.error.code, RpcErrorCode.badRequest.wireName);
        expect(error.error.message, contains('clientStream procedure'));
      },
    );

    test(
      'When a client stream procedure is called as unary then it is rejected',
      () async {
        call('math.sum', RpcWebSocketCallKind.unary);

        final error = await nextError();
        expect(error.error.code, RpcErrorCode.badRequest.wireName);
      },
    );

    test(
      'When inputs arrive for an unknown call then they are ignored',
      () async {
        sendFrame(const RpcWebSocketSendFrame(id: 'gone', data: 1));
        sendFrame(const RpcWebSocketEndFrame('gone'));
        call('math.sum', RpcWebSocketCallKind.clientStream);

        expect(await nextFrame(), isA<RpcWebSocketPullFrame>());
      },
    );
  });

  group('Given the WebSocket client calling streamed-input procedures', () {
    late RpcHttpServer server;
    late WebSocketRpcTransport transport;
    late RpcInputStreamCaller caller;
    late Completer<void> releaseSlowReader;
    late Completer<void> handlerCancelled;

    setUp(() async {
      releaseSlowReader = Completer<void>();
      handlerCancelled = Completer<void>();
      final procedures = RpcProcedureRegistry([
        _clientStream('math.sum', (_, inputs) async {
          var total = 0;
          await for (final input in inputs) {
            total += input['n']! as int;
          }
          return {'total': total};
        }),
        _bidi('chat.echo', (_, inputs) => inputs),
        _bidi(
          'chat.slow',
          (_, inputs) => inputs.asyncMap((input) async {
            await releaseSlowReader.future;
            return input;
          }),
        ),
        _bidi('chat.failSecond', (_, inputs) async* {
          var count = 0;
          await for (final input in inputs) {
            if (++count == 2) throw RpcException.conflict('second input');
            yield input;
          }
        }),
        _bidi('chat.hold', (_, inputs) {
          final reading = inputs.listen(null);
          return StreamController<JsonObject>(
            onCancel: () {
              handlerCancelled.complete();
              return reading.cancel();
            },
          ).stream;
        }),
      ]);
      server = await RpcHttpApp(
        procedures: procedures,
        upgradeHandlers: [
          RpcWebSocketUpgradeHandler(
            procedures: procedures,
            options: const RpcWebSocketServerOptions(inputWindow: 4),
          ),
        ],
      ).listen(0, hostname: InternetAddress.loopbackIPv4.address);
      transport = await WebSocketRpcTransport.connect(
        Uri.parse('ws://${server.address.address}:${server.port}/rpc/ws'),
        reconnect: const WebSocketReconnectPolicy(
          retry: RetryPolicy(initialDelay: Duration(hours: 1)),
        ),
      );
      caller = RpcInputStreamCaller(transport);
    });

    tearDown(() async {
      if (!releaseSlowReader.isCompleted) releaseSlowReader.complete();
      await transport.close();
      await server.close(force: true);
    });

    Stream<Object?> numbers(Iterable<int> values) =>
        Stream.fromIterable(values.map((n) => {'n': n}));

    test(
      'When a client stream sends inputs then the result is decoded',
      () async {
        final total = await caller.clientStream(
          method: 'math.sum',
          inputs: numbers(List.generate(50, (index) => index + 1)),
          decode: (data) => (data! as JsonObject)['total'],
        );

        expect(total, 1275);
        expect(transport.pendingCalls, 0);
      },
    );

    test(
      'When a bidirectional call sends inputs then each output is decoded',
      () async {
        final outputs = await caller
            .bidiStream(
              method: 'chat.echo',
              inputs: numbers([1, 2, 3]),
              decode: (data) => (data! as JsonObject)['n'],
            )
            .toList();

        expect(outputs, [1, 2, 3]);
        expect(transport.pendingCalls, 0);
      },
    );

    test('When the handler does not read then the client sends no more than the window', () async {
      var produced = 0;
      final inputs = Stream.fromIterable(List.generate(20, (index) => index))
          .map((n) {
            produced++;
            return {'n': n};
          });

      final outputs = caller
          .bidiStream(
            method: 'chat.slow',
            inputs: inputs,
            decode: (data) => (data! as JsonObject)['n'],
          )
          .toList();
      await Future<void>.delayed(const Duration(milliseconds: 200));
      final producedBeforeRelease = produced;
      releaseSlowReader.complete();

      expect(producedBeforeRelease, 4);
      expect(await outputs, List.generate(20, (index) => index));
    });

    test('When the procedure fails then the call fails and the inputs are cancelled', () async {
      final inputsCancelled = Completer<void>();
      final inputs = StreamController<Object?>(
        onCancel: inputsCancelled.complete,
      );
      inputs
        ..add({'n': 1})
        ..add({'n': 2});

      final outputs = caller
          .bidiStream(
            method: 'chat.failSecond',
            inputs: inputs.stream,
            decode: (data) => data,
          )
          .toList();

      await expectLater(
        outputs,
        throwsA(
          isA<RpcException>().having(
            (error) => error.code,
            'code',
            RpcErrorCode.conflict,
          ),
        ),
      );
      await inputsCancelled.future;
      expect(transport.pendingCalls, 0);
    });

    test('When the subscription is cancelled then the inputs and the handler are cancelled', () async {
      final inputsCancelled = Completer<void>();
      final inputs = StreamController<Object?>(
        onCancel: inputsCancelled.complete,
      );
      final subscription = caller
          .bidiStream(
            method: 'chat.hold',
            inputs: inputs.stream,
            decode: (data) => data,
          )
          .listen(null);
      inputs.add({'n': 1});
      await Future<void>.delayed(const Duration(milliseconds: 100));

      await subscription.cancel();

      await inputsCancelled.future;
      await handlerCancelled.future;
      expect(transport.pendingCalls, 0);
    });

    test(
      'When the cancellation signal fires then the call ends as cancelled',
      () async {
        final cancellation = RpcCancellationSource();
        final result = caller.clientStream(
          method: 'math.sum',
          inputs: StreamController<Object?>().stream,
          options: RpcCallOptions(cancellation: cancellation.signal),
          decode: (data) => data,
        );

        cancellation.cancel();

        await expectLater(
          result,
          throwsA(
            isA<RpcException>().having(
              (error) => error.code,
              'code',
              RpcErrorCode.cancelled,
            ),
          ),
        );
      },
    );

    test('When the connection drops mid-call then the call fails instead of resuming', () async {
      final inputs = StreamController<Object?>()..add({'n': 1});
      final result = caller.clientStream(
        method: 'math.sum',
        inputs: inputs.stream,
        decode: (data) => data,
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));

      await server.close(force: true);

      await expectLater(
        result,
        throwsA(
          isA<RpcClientException>().having(
            (error) => error.kind,
            'kind',
            RpcClientErrorKind.connection,
          ),
        ),
      );
      expect(transport.pendingCalls, 0);
    });

    test(
      'When an input holds a file then the call fails as an encoding error',
      () async {
        final result = caller.clientStream(
          method: 'math.sum',
          inputs: Stream.value({
            'file': RpcFile(filename: 'a.txt', bytes: Uint8List(1)),
          }),
          decode: (data) => data,
        );

        await expectLater(
          result,
          throwsA(
            isA<RpcClientException>()
                .having(
                  (error) => error.kind,
                  'kind',
                  RpcClientErrorKind.encoding,
                )
                .having((error) => error.message, 'message', contains('files')),
          ),
        );
      },
    );
  });
}

ProcedureMetadata _metadata(String method, RpcProcedureKind kind) {
  final [namespace, name] = method.split('.');
  return ProcedureMetadata(
    rpcMethod: method,
    controllerNamespace: namespace,
    methodName: name,
    inputTypeCode: 'JsonObject',
    outputTypeCode: 'JsonObject',
    kind: kind,
  );
}

JsonObject _decode(Object? raw) => raw! as JsonObject;

RpcClientStreamProcedure<JsonObject, JsonObject> _clientStream(
  String method,
  RpcClientStreamHandler<JsonObject, JsonObject> handler,
) => RpcClientStreamProcedure(
  method: method,
  metadata: _metadata(method, RpcProcedureKind.clientStream),
  decodeInput: _decode,
  encodeOutput: (output) => output,
  handler: handler,
);

RpcBidiStreamProcedure<JsonObject, JsonObject> _bidi(
  String method,
  RpcBidiStreamHandler<JsonObject, JsonObject> handler, {
  List<RpcGuard> guards = const [],
}) => RpcBidiStreamProcedure(
  guards: guards,
  method: method,
  metadata: _metadata(method, RpcProcedureKind.bidiStream),
  decodeInput: _decode,
  encodeOutput: (output) => output,
  handler: handler,
);

RpcStreamProcedure<Null, JsonObject> _stream(String method) =>
    RpcStreamProcedure<Null, JsonObject>(
      method: method,
      metadata: _metadata(method, RpcProcedureKind.serverStream),
      decodeInput: (_) => null,
      encodeOutput: (output) => output,
      handler: (_, _) => Stream<JsonObject>.periodic(
        const Duration(seconds: 1),
        (_) => const {'tick': true},
      ),
    );

final class _DenyGuard implements RpcGuard {
  @override
  void canActivate(RpcGuardContext context) =>
      throw RpcException.forbidden('denied');
}
