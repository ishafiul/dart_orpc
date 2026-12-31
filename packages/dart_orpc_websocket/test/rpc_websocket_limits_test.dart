import 'dart:async';
import 'dart:io';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:dart_orpc_websocket/dart_orpc_websocket.dart';
import 'package:test/test.dart';

const _codec = RpcWebSocketFrameCodec();
const _streamLimit = 1024;

/// What one client may make a server run and hold.
void main() {
  late RpcWebSocketUpgradeHandler handler;
  late RpcHttpServer server;

  /// Ends the handlers that ignore their cancellation.
  late Completer<void> release;
  late int running;

  setUp(() {
    release = Completer();
    running = 0;
  });

  Future<int> work() async {
    running++;
    await release.future;
    running--;
    return 1;
  }

  final procedures = RpcProcedureRegistry([
    RpcClientStreamProcedure<Object?, Object?>(
      method: 'work.clientStream',
      metadata: _metadata('work.clientStream', RpcProcedureKind.clientStream),
      decodeInput: (raw) => raw,
      encodeOutput: (value) => value,
      handler: (_, _) => work(),
    ),
    RpcBidiStreamProcedure<Object?, Object?>(
      method: 'work.bidi',
      metadata: _metadata('work.bidi', RpcProcedureKind.bidiStream),
      decodeInput: (raw) => raw,
      encodeOutput: (value) => value,
      handler: (_, _) async* {
        yield await work();
      },
    ),
    RpcClientStreamProcedure<Object?, Object?>(
      method: 'read.all',
      metadata: _metadata('read.all', RpcProcedureKind.clientStream),
      decodeInput: (raw) => raw,
      encodeOutput: (value) => value,
      handler: (_, inputs) => inputs.length,
    ),
    // Listens, and takes nothing until released.
    RpcClientStreamProcedure<Object?, Object?>(
      method: 'read.slowly',
      metadata: _metadata('read.slowly', RpcProcedureKind.clientStream),
      decodeInput: (raw) => raw,
      encodeOutput: (value) => value,
      handler: (_, inputs) async {
        final done = Completer<int>();
        var count = 0;
        final reading = inputs.listen(
          (_) => count++,
          onDone: () => done.complete(count),
          onError: (_) => done.complete(-1),
        )..pause();
        await release.future;
        reading.resume();
        return done.future;
      },
    ),
  ]);

  Future<void> start(RpcWebSocketServerOptions options) async {
    handler = RpcWebSocketUpgradeHandler(
      procedures: procedures,
      options: options,
    );
    server = await RpcHttpApp(
      procedures: procedures,
      upgradeHandlers: [handler],
    ).listen(0, hostname: InternetAddress.loopbackIPv4.address);
    addTearDown(() async {
      if (!release.isCompleted) release.complete();
      await server.close(force: true);
    });
  }

  Future<_Client> connect({Map<String, String>? headers}) async {
    final socket = await WebSocket.connect(
      'ws://127.0.0.1:${server.port}/rpc/ws',
      protocols: const [rpcWebSocketSubprotocol],
      headers: headers,
    );
    addTearDown(socket.close);
    return _Client(socket);
  }

  group('Given handlers that ignore their cancellation', () {
    for (final (method, kind) in [
      ('work.clientStream', RpcWebSocketCallKind.clientStream),
      ('work.bidi', RpcWebSocketCallKind.bidiStream),
    ]) {
      test('When a client calls and cancels $method in a loop Then only a '
          'limited number runs', () async {
        await start(const RpcWebSocketServerOptions());
        final client = await connect();

        for (var i = 0; i < _streamLimit + 500; i++) {
          client
            ..call('$i', method, kind)
            ..send(RpcWebSocketCancelFrame('$i'));
        }
        client.call('last', method, kind);

        final refused = await client.errorOf('last');
        expect(refused, RpcErrorCode.resourceExhausted.wireName);
        expect(running, _streamLimit);

        release.complete();
        await pumpEventQueue();
        client.call('after', 'read.all', RpcWebSocketCallKind.clientStream);
        await client.frame((frame) => frame is RpcWebSocketPullFrame);
        expect(running, 0);
      });
    }

    test('When the cancelled handler only waits for inputs Then it does not '
        'count', () async {
      await start(const RpcWebSocketServerOptions());
      final client = await connect();

      for (var i = 0; i < _streamLimit + 100; i++) {
        client.call('$i', 'read.all', RpcWebSocketCallKind.clientStream);
        await client.frame(
          (frame) => frame is RpcWebSocketPullFrame && frame.id == '$i',
        );
        client.send(RpcWebSocketCancelFrame('$i'));
      }

      client
        ..call('last', 'read.all', RpcWebSocketCallKind.clientStream)
        ..send(const RpcWebSocketEndFrame('last'));
      await client.frame(
        (frame) => frame is RpcWebSocketResultFrame && frame.id == 'last',
      );
    });
  });

  group('Given a limit on the bytes of unread inputs', () {
    const frameBytes = 64 * 1024;
    const options = RpcWebSocketServerOptions(
      maxFrameBytes: frameBytes,
      maxBufferedInputBytesPerConnection: 4 * frameBytes,
    );
    final input = 'x' * (frameBytes - 100);

    test('When many calls share it Then each is asked for one input', () async {
      await start(options);
      final client = await connect();

      client.call('0', 'read.slowly', RpcWebSocketCallKind.clientStream);
      final first = await client.pull('0');
      for (var i = 1; i < 4; i++) {
        client.call('$i', 'read.slowly', RpcWebSocketCallKind.clientStream);
        expect(await client.pull('$i'), 1);
      }

      expect(first, 2, reason: 'half the limit at the largest frame');
    });

    test('When a client goes over it Then only that call fails', () async {
      await start(options);
      final client = await connect();
      for (var i = 0; i < 5; i++) {
        client.call('$i', 'read.slowly', RpcWebSocketCallKind.clientStream);
        await client.pull('$i');
      }

      for (var i = 0; i < 5; i++) {
        client.send(RpcWebSocketSendFrame(id: '$i', data: input));
      }

      expect(
        await client.errorOf('4'),
        RpcErrorCode.resourceExhausted.wireName,
      );
      release.complete();
      for (var i = 0; i < 4; i++) {
        client.send(RpcWebSocketEndFrame('$i'));
        final result = await client.frame(
          (frame) => frame is RpcWebSocketResultFrame && frame.id == '$i',
        );
        expect((result as RpcWebSocketResultFrame).data, 1);
      }
    });

    test('When a call ends Then its unread inputs make room', () async {
      await start(options);
      final client = await connect();

      // Each round fills half of the limit.
      for (var i = 0; i < 10; i++) {
        client.call('$i', 'read.slowly', RpcWebSocketCallKind.clientStream);
        expect(await client.pull('$i'), 2);
        client
          ..send(RpcWebSocketSendFrame(id: '$i', data: input))
          ..send(RpcWebSocketSendFrame(id: '$i', data: input))
          ..send(RpcWebSocketCancelFrame('$i'));
      }
    });

    test('When the inputs turn out small Then more are asked for', () async {
      await start(options);
      final client = await connect();
      client.call('1', 'read.all', RpcWebSocketCallKind.clientStream);
      expect(await client.pull('1'), 2);

      client.send(const RpcWebSocketSendFrame(id: '1', data: 1));

      expect(await client.pull('1'), 15);
    });
  });

  group('Given a limit on the connections of one client', () {
    test(
      'When a client reaches it Then it gets 503 until one closes',
      () async {
        await start(
          const RpcWebSocketServerOptions(maxConnectionsPerClient: 2),
        );
        final first = await connect();
        await connect();

        await expectLater(connect(), throwsA(isA<WebSocketException>()));

        await first.socket.close();
        while (handler.activeConnections > 1) {
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
        await connect();
      },
    );

    test('When clientKey tells clients apart Then each has its own', () async {
      await start(
        RpcWebSocketServerOptions(
          maxConnectionsPerClient: 1,
          clientKey: (request, _) => request.headers.value('x-client') ?? '',
        ),
      );

      await connect(headers: {'x-client': 'a'});
      await connect(headers: {'x-client': 'b'});

      await expectLater(
        connect(headers: {'x-client': 'a'}),
        throwsA(isA<WebSocketException>()),
      );
    });
  });
}

ProcedureMetadata _metadata(String method, RpcProcedureKind kind) =>
    ProcedureMetadata(
      rpcMethod: method,
      controllerNamespace: method.split('.').first,
      methodName: method.split('.').last,
      outputTypeCode: 'Object?',
      kind: kind,
    );

final class _Client {
  _Client(this.socket) {
    socket.listen((data) {
      _frames.add(_codec.decode(data));
      _changed.complete();
      _changed = Completer();
    });
  }

  final WebSocket socket;
  final List<RpcWebSocketFrame> _frames = [];
  Completer<void> _changed = Completer();

  void send(RpcWebSocketFrame frame) => socket.add(_codec.encode(frame));

  void call(String id, String method, RpcWebSocketCallKind kind) =>
      send(RpcWebSocketCallFrame(id: id, kind: kind, method: method));

  /// Takes the first frame that matches, once it came.
  Future<RpcWebSocketFrame> frame(
    bool Function(RpcWebSocketFrame frame) matches,
  ) async {
    while (true) {
      final index = _frames.indexWhere(matches);
      if (index >= 0) return _frames.removeAt(index);
      await _changed.future.timeout(const Duration(seconds: 10));
    }
  }

  Future<String> errorOf(String id) async {
    final error = await frame(
      (frame) => frame is RpcWebSocketErrorFrame && frame.id == id,
    );
    return (error as RpcWebSocketErrorFrame).error.code;
  }

  Future<int> pull(String id) async {
    final pull = await frame(
      (frame) => frame is RpcWebSocketPullFrame && frame.id == id,
    );
    return (pull as RpcWebSocketPullFrame).count;
  }
}
