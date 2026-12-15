import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dart_orpc_client/dart_orpc_client.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:test/test.dart';

const _codec = RpcWebSocketFrameCodec();
const _deadline = Duration(seconds: 5);

void main() {
  group('Given a WebSocket transport calling a streamed-input procedure', () {
    late _ScriptedServer server;
    late WebSocketRpcTransport transport;

    setUp(() async {
      server = await _ScriptedServer.start();
      transport = await WebSocketRpcTransport.connect(server.uri);
      addTearDown(transport.close);
    });

    test('When the server grants inputs then the client sends only that many and pauses', () async {
      final produced = <int>[];
      final inputs = Stream.fromIterable([1, 2, 3, 4, 5]).map((n) {
        produced.add(n);
        return {'n': n};
      });
      final result = transport.clientStream('math.sum', inputs).single;

      final call = await server.nextCall();
      expect(call.kind, RpcWebSocketCallKind.clientStream);
      expect(call.input, isNull);
      expect(produced, isEmpty);

      server.send(RpcWebSocketPullFrame(id: call.id, count: 2));
      final first = [await server.next(), await server.next()];
      await pumpEventQueue();
      expect(produced, [1, 2]);

      server.send(RpcWebSocketPullFrame(id: call.id, count: 8));
      final rest = [
        await server.next(),
        await server.next(),
        await server.next(),
        await server.next(),
      ];
      server.send(RpcWebSocketResultFrame(id: call.id, data: {'total': 15}));

      expect([...first, ...rest.take(3)].map((frame) => frame.toJson()), [
        for (final n in [1, 2, 3, 4, 5])
          RpcWebSocketSendFrame(id: call.id, data: {'n': n}).toJson(),
      ]);
      expect(rest.last.toJson(), RpcWebSocketEndFrame(call.id).toJson());
      expect(await result.timeout(_deadline), {'total': 15});
      expect(transport.pendingCalls, 0);
    });

    test(
      'When a bidirectional call gets outputs then they stream until complete',
      () async {
        final inputs = StreamController<Object?>();
        final outputs = transport
            .bidiStream('chat.talk', inputs.stream)
            .toList();
        final call = await server.nextCall();
        expect(call.kind, RpcWebSocketCallKind.bidiStream);

        server
          ..send(RpcWebSocketPullFrame(id: call.id, count: 4))
          ..send(RpcWebSocketNextFrame(id: call.id, data: 'a'))
          ..send(RpcWebSocketNextFrame(id: call.id, data: 'b'))
          ..send(RpcWebSocketCompleteFrame(call.id));

        expect(await outputs.timeout(_deadline), ['a', 'b']);
        expect(inputs.hasListener, isFalse);
        expect(transport.pendingCalls, 0);
      },
    );

    test('When the server fails the call then the error is emitted and the inputs are cancelled', () async {
      final inputsCancelled = Completer<void>();
      final inputs = StreamController<Object?>(
        onCancel: inputsCancelled.complete,
      );
      final outputs = transport.bidiStream('chat.talk', inputs.stream);
      final errors = expectLater(
        outputs,
        emitsError(
          isA<RpcException>().having(
            (error) => error.code,
            'code',
            RpcErrorCode.conflict,
          ),
        ),
      );
      final call = await server.nextCall();
      server
        ..send(RpcWebSocketPullFrame(id: call.id, count: 1))
        ..send(
          RpcWebSocketErrorFrame(
            id: call.id,
            error: const RpcErrorBody(code: 'CONFLICT', message: 'busy'),
          ),
        );

      await errors;
      await inputsCancelled.future.timeout(_deadline);
    });

    test('When the subscriber cancels then a cancel frame is sent and the inputs are cancelled', () async {
      final inputsCancelled = Completer<void>();
      final inputs = StreamController<Object?>(
        onCancel: inputsCancelled.complete,
      );
      final subscription = transport
          .bidiStream('chat.talk', inputs.stream)
          .listen(null);
      final call = await server.nextCall();
      server.send(RpcWebSocketPullFrame(id: call.id, count: 1));
      await pumpEventQueue();

      await subscription.cancel();

      expect(
        (await server.next()).toJson(),
        RpcWebSocketCancelFrame(call.id).toJson(),
      );
      await inputsCancelled.future.timeout(_deadline);
      expect(transport.pendingCalls, 0);
    });

    test('When the input stream fails then the call fails with its error and is cancelled on the server', () async {
      final result = transport
          .clientStream(
            'math.sum',
            Stream<Object?>.error(StateError('sensor offline')),
          )
          .single;
      final call = await server.nextCall();
      server.send(RpcWebSocketPullFrame(id: call.id, count: 1));

      await expectLater(result, throwsA(isA<StateError>()));
      expect(
        (await server.next()).toJson(),
        RpcWebSocketCancelFrame(call.id).toJson(),
      );
      expect(transport.pendingCalls, 0);
    });

    test('When an input holds a file then the call fails as an encoding error and is cancelled on the server', () async {
      final result = transport
          .clientStream(
            'math.sum',
            Stream.value({
              'file': RpcFile(filename: 'a.txt', bytes: Uint8List(1)),
            }),
          )
          .single;
      final call = await server.nextCall();
      server.send(RpcWebSocketPullFrame(id: call.id, count: 1));

      await expectLater(
        result,
        throwsA(
          isA<RpcClientException>()
              .having(
                (error) => error.kind,
                'kind',
                RpcClientErrorKind.encoding,
              )
              .having(
                (error) => error.message,
                'message',
                contains('HttpRpcTransport'),
              ),
        ),
      );
      expect(
        (await server.next()).toJson(),
        RpcWebSocketCancelFrame(call.id).toJson(),
      );
    });

    test('When a pull names an unknown call then it is ignored', () async {
      final result = transport.send(const RpcRequest(method: 'test.ping'));
      final call = await server.nextCall();
      server.send(const RpcWebSocketPullFrame(id: 'gone', count: 1));
      server.send(RpcWebSocketResultFrame(id: call.id, data: 'pong'));

      expect(await result.timeout(_deadline), 'pong');
    });

    for (final (name, frameFor)
        in <(String, RpcWebSocketFrame Function(String))>[
          (
            'a result for a bidirectional call',
            (id) => RpcWebSocketResultFrame(id: id, data: 1),
          ),
          (
            'a next frame for a client stream',
            (id) => RpcWebSocketNextFrame(id: id, data: 1),
          ),
          (
            'a complete frame for a client stream',
            (id) => RpcWebSocketCompleteFrame(id),
          ),
        ]) {
      test(
        'When the server sends $name then the call fails as an invalid response',
        () async {
          final bidi = name.contains('bidirectional');
          final stream = bidi
              ? transport.bidiStream('chat.talk', const Stream.empty())
              : transport.clientStream('math.sum', const Stream.empty());
          final failure = expectLater(
            stream,
            emitsError(
              isA<RpcClientException>().having(
                (error) => error.kind,
                'kind',
                RpcClientErrorKind.invalidResponse,
              ),
            ),
          );
          final call = await server.nextCall();

          server.send(frameFor(call.id));

          await failure;
        },
      );
    }

    test('When the server grants inputs to a unary call then the transport fails as an invalid response', () async {
      final result = transport.send(const RpcRequest(method: 'test.ping'));
      final call = await server.nextCall();

      server.send(RpcWebSocketPullFrame(id: call.id, count: 1));

      await expectLater(
        result,
        throwsA(
          isA<RpcClientException>().having(
            (error) => error.kind,
            'kind',
            RpcClientErrorKind.invalidResponse,
          ),
        ),
      );
    });

    test(
      'When the transport is closed then a new call fails as closed',
      () async {
        await transport.close();

        await expectLater(
          transport.clientStream('math.sum', const Stream.empty()),
          emitsError(
            isA<RpcClientException>().having(
              (error) => error.kind,
              'kind',
              RpcClientErrorKind.closed,
            ),
          ),
        );
      },
    );
  });

  test('Given a reconnecting transport When the connection drops mid-call Then the streamed-input call fails', () async {
    final server = await _ScriptedServer.start();
    final transport = await WebSocketRpcTransport.connect(
      server.uri,
      reconnect: const WebSocketReconnectPolicy(
        retry: RetryPolicy(initialDelay: Duration(hours: 1)),
      ),
    );
    addTearDown(transport.close);
    final inputs = StreamController<Object?>();
    final result = transport.clientStream('math.sum', inputs.stream).single;
    final call = await server.nextCall();
    server.send(RpcWebSocketPullFrame(id: call.id, count: 1));
    await pumpEventQueue();

    await server.dropConnection();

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
    expect(inputs.hasListener, isFalse);
  });
}

/// A WebSocket server whose frames a test reads and answers one by one.
final class _ScriptedServer {
  _ScriptedServer._(this.uri, this._sockets);

  static Future<_ScriptedServer> start() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final sockets = StreamController<WebSocket>();
    server.listen((request) async {
      sockets.add(
        await WebSocketTransformer.upgrade(
          request,
          protocolSelector: (protocols) => rpcWebSocketSubprotocol,
        ),
      );
    });
    return _ScriptedServer._(
      Uri.parse('ws://${server.address.address}:${server.port}/rpc/ws'),
      StreamIterator(sockets.stream),
    );
  }

  final Uri uri;
  final StreamIterator<WebSocket> _sockets;
  WebSocket? _socket;
  StreamIterator<Object?>? _frames;

  Future<RpcWebSocketFrame> next() async {
    if (_frames == null) {
      expect(await _sockets.moveNext().timeout(_deadline), isTrue);
      _socket = _sockets.current;
      _frames = StreamIterator(_socket!);
    }
    expect(await _frames!.moveNext().timeout(_deadline), isTrue);
    return _codec.decode(_frames!.current);
  }

  Future<RpcWebSocketCallFrame> nextCall() async =>
      await next() as RpcWebSocketCallFrame;

  void send(RpcWebSocketFrame frame) => _socket!.add(_codec.encode(frame));

  Future<void> dropConnection() async {
    await _socket!.close();
    await _frames!.cancel();
  }
}
