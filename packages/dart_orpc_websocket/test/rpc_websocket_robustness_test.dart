import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:dart_orpc_websocket/dart_orpc_websocket.dart';
import 'package:test/test.dart';

/// What one client can do to a server that others use too: every error must
/// stay inside its call or connection. An uncaught one fails these tests, as
/// it would stop a server.
void main() {
  group('Given a client that sends a malformed frame', () {
    for (final (name, text) in [
      ('type', jsonEncode({'type': 'x' * 500})),
      ('non-ASCII type', jsonEncode({'type': 'é' * 500})),
      ('kind', jsonEncode({'type': 'call', 'id': '1', 'kind': 'x' * 500})),
    ]) {
      test('When its $name is too long for a close reason Then only its '
          'connection closes', () async {
        final server = await _Server.start();
        final socket = await server.connect();
        final closed = socket.listen((_) {}).asFuture<void>();

        socket.add(text);
        await closed.timeout(const Duration(seconds: 2));

        expect(socket.closeCode, WebSocketStatus.protocolError);
        expect(socket.closeReason, isNotEmpty);
        expect(utf8.encode(socket.closeReason!).length, lessThan(124));
        await pumpEventQueue();
        expect(server.handler.activeConnections, 0);
        expect(server.errors, isEmpty);
      });
    }
  });

  group('Given a client that reads slower than its streams send', () {
    late _Server server;
    late WebSocket socket;
    late StreamIterator<Object?> frames;
    const events = 5000;
    // Far more than the kernel buffers for a client that does not read.
    final payload = 'x' * 10000;
    var produced = 0;

    Future<Map<String, Object?>> next() async =>
        (await _next(frames))! as Map<String, Object?>;

    Stream<Object?> source() async* {
      for (var i = 0; i < events; i++) {
        produced++;
        yield payload;
      }
    }

    setUp(() async {
      produced = 0;
      server = await _Server.start(
        procedures: [
          _stream('events', source),
          _unary('answer', () async => 7),
        ],
      );
      socket = await server.connect();
      // It reads only when asked for the next frame.
      frames = StreamIterator(socket.map(_decode));
    });

    test('When it stops reading Then the streams wait and every event '
        'arrives once it reads on', () async {
      for (final id in ['1', '2']) {
        socket.add(_call(id, 'events', kind: RpcWebSocketCallKind.stream));
      }
      final first = await next();
      await Future<void>.delayed(const Duration(seconds: 1));
      final producedWhilePaused = produced;
      await Future<void>.delayed(const Duration(milliseconds: 300));

      expect(produced, producedWhilePaused);
      expect(produced, lessThan(2 * events));

      final counts = {'1': 0, '2': 0, first['id']! as String: 1};
      var completed = 0;
      while (completed < 2) {
        final frame = await next();
        if (frame['type'] == 'complete') {
          completed++;
        } else {
          expect(frame['type'], 'next');
          counts.update(frame['id']! as String, (count) => count + 1);
        }
      }
      expect(counts, {'1': events, '2': events});
    });

    test('When it calls while its streams fill the connection Then the call '
        'gets its result', () async {
      for (var id = 0; id < 10; id++) {
        socket.add(_call('$id', 'events', kind: RpcWebSocketCallKind.stream));
      }
      await next();
      await Future<void>.delayed(const Duration(milliseconds: 500));

      socket.add(_call('unary', 'answer'));

      var frame = await next();
      while (frame['id'] != 'unary') {
        expect(frame['type'], 'next');
        frame = await next();
      }
      expect(frame, {'type': 'result', 'id': 'unary', 'data': 7});
    });

    test('When the server closes Then it does not wait long for the '
        'client', () async {
      socket.add(_call('1', 'events', kind: RpcWebSocketCallKind.stream));
      await next();
      await Future<void>.delayed(const Duration(milliseconds: 500));

      await server.handler
          .close(gracePeriod: Duration.zero)
          .timeout(const Duration(seconds: 5));
    });
  });

  group('Given a stream that emits an event no frame can carry', () {
    for (final (name, event, error) in <(String, Object, TypeMatcher<Object>)>[
      ('too large', 'x' * 5000, isA<RpcWebSocketProtocolException>()),
      ('not JSON', double.nan, isA<JsonUnsupportedObjectError>()),
    ]) {
      test(
        'When it is $name Then that call fails and the others go on',
        () async {
          final server = await _Server.start(
            options: const RpcWebSocketServerOptions(maxFrameBytes: 1000),
            procedures: [
              _stream('events', () => Stream.fromIterable([1, event, 2])),
            ],
          );
          final socket = await server.connect();
          final frames = StreamIterator(socket.map(_decode));

          socket.add(_call('1', 'events', kind: RpcWebSocketCallKind.stream));

          expect(await _next(frames), {'type': 'next', 'id': '1', 'data': 1});
          expect(
            await _next(frames),
            containsPair('error', containsPair('code', 'INTERNAL_ERROR')),
          );
          expect(server.errors, [error]);

          socket.add(_call('2', 'missing'));
          expect(await _next(frames), containsPair('id', '2'));
        },
      );
    }
  });

  group('Given a stream whose cleanup throws', () {
    Stream<int> events() async* {
      try {
        for (var value = 0; ; value++) {
          yield value;
          await Future<void>.delayed(const Duration(milliseconds: 1));
        }
      } finally {
        throw StateError('cleanup failed');
      }
    }

    late _Server server;
    late WebSocket socket;
    late StreamIterator<Object?> frames;

    setUp(() async {
      server = await _Server.start(procedures: [_stream('events', events)]);
      socket = await server.connect();
      frames = StreamIterator(socket.map(_decode));
      for (final id in ['1', '2']) {
        socket.add(_call(id, 'events', kind: RpcWebSocketCallKind.stream));
      }
      await _next(frames);
      await _next(frames);
    });

    test('When a call is cancelled Then the error is reported and the '
        'connection goes on', () async {
      socket.add(_cancel('1'));
      await _until(() => server.errors.isNotEmpty);

      expect(server.errors, [isA<StateError>()]);
      expect(await _next(frames), containsPair('type', 'next'));
    });

    test('When the client disconnects Then the error of each call is '
        'reported', () async {
      await socket.close();
      await _until(() => server.errors.length == 2);

      expect(server.errors, everyElement(isA<StateError>()));
      expect(server.handler.activeConnections, 0);
    });

    test('When the server shuts down Then the connection still closes with '
        'going away', () async {
      await server.handler.close(gracePeriod: Duration.zero);
      while (await frames.moveNext()) {}

      expect(socket.closeCode, WebSocketStatus.goingAway);
      await _until(() => server.errors.length == 2);
      expect(server.errors, everyElement(isA<StateError>()));
    });
  });

  group('Given a bidirectional call whose handler waits for an input', () {
    late _Server server;
    late WebSocket socket;

    setUp(() async {
      server = await _Server.start(
        procedures: [
          RpcBidiStreamProcedure<Object?, Object?>(
            method: 'echo',
            metadata: const ProcedureMetadata(
              rpcMethod: 'echo',
              controllerNamespace: 'test',
              methodName: 'echo',
              outputTypeCode: 'Object?',
              kind: RpcProcedureKind.bidiStream,
            ),
            decodeInput: (input) => input,
            encodeOutput: (output) => output,
            handler: (_, inputs) async* {
              await for (final input in inputs) {
                yield input;
              }
            },
          ),
        ],
      );
      socket = await server.connect();
      final frames = StreamIterator(socket.map(_decode));
      socket.add(_call('1', 'echo', kind: RpcWebSocketCallKind.bidiStream));
      expect(await _next(frames), containsPair('type', 'pull'));
      unawaited(frames.moveNext());
    });

    test(
      'When the client disconnects Then its connection is forgotten',
      () async {
        await socket.close();

        await _until(() => server.handler.activeConnections == 0);
      },
    );

    test('When the server shuts down Then it does not wait for the '
        'handler', () async {
      await server.handler
          .close(gracePeriod: Duration.zero)
          .timeout(const Duration(seconds: 2));

      await _until(() => server.handler.activeConnections == 0);
    });
  });

  group('Given a cancelled call whose handler still runs', () {
    late _Server server;
    late WebSocket socket;
    late StreamIterator<Object?> frames;
    late List<Completer<Object?>> handlers;

    setUp(() async {
      handlers = [];
      server = await _Server.start(
        procedures: [
          _unary('wait', () {
            final handler = Completer<Object?>();
            handlers.add(handler);
            return handler.future;
          }),
        ],
      );
      socket = await server.connect();
      frames = StreamIterator(socket.map(_decode));
      socket.add(_call('1', 'wait'));
      await _until(() => handlers.length == 1);
      socket.add(_cancel('1'));
    });

    for (final (name, finish) in <(String, void Function(Completer<Object?>))>[
      ('completes', (handler) => handler.complete('old')),
      ('fails', (handler) => handler.completeError(StateError('old'))),
    ]) {
      test('When its id is reused and it $name Then the new call gets its own '
          'result', () async {
        socket.add(_call('1', 'wait'));
        await _until(() => handlers.length == 2);

        finish(handlers.first);
        await pumpEventQueue();
        handlers.last.complete('new');

        expect(await _next(frames), {
          'type': 'result',
          'id': '1',
          'data': 'new',
        });
        expect(server.errors, isEmpty);
      });
    }
  });

  group('Given a client that cancels each call right away', () {
    test('When the handlers go on Then they count as active calls until they '
        'end', () async {
      final handlers = <Completer<Object?>>[];
      final server = await _Server.start(
        options: const RpcWebSocketServerOptions(
          maxActiveCallsPerConnection: 3,
        ),
        procedures: [
          _unary('wait', () {
            final handler = Completer<Object?>();
            handlers.add(handler);
            return handler.future;
          }),
        ],
      );
      final socket = await server.connect();
      final frames = StreamIterator(socket.map(_decode));

      for (var id = 0; id < 20; id++) {
        socket
          ..add(_call('$id', 'wait'))
          ..add(_cancel('$id'));
      }
      for (var id = 3; id < 20; id++) {
        expect(await _next(frames), {
          'type': 'error',
          'id': '$id',
          'error': containsPair('code', 'RESOURCE_EXHAUSTED'),
        });
      }
      expect(handlers, hasLength(3));

      for (final handler in handlers.toList()) {
        handler.complete(null);
      }
      await pumpEventQueue();
      socket.add(_call('again', 'wait'));
      await _until(() => handlers.length == 4);
      handlers.last.complete('done');
      expect(await _next(frames), containsPair('data', 'done'));
    });

    test('When its streams never stop Then the connection runs a bounded '
        'number of them', () async {
      var running = 0;
      final server = await _Server.start(
        procedures: [
          _stream('stuck', () async* {
            running++;
            await Completer<void>().future;
          }),
        ],
      );
      final socket = await server.connect();
      final frames = StreamIterator(socket.map(_decode));

      for (var id = 0; id < 1025; id++) {
        socket.add(_call('$id', 'stuck', kind: RpcWebSocketCallKind.stream));
        await _until(() => running == id + 1 || id == 1024);
        socket.add(_cancel('$id'));
      }

      expect(await _next(frames), containsPair('id', '1024'));
      expect(running, 1024);
    });
  });

  group('Given an authorizer that takes a while', () {
    test('When more clients than the limit connect at once Then the others '
        'get 503', () async {
      final authorized = Completer<void>();
      final server = await _Server.start(
        options: RpcWebSocketServerOptions(
          maxConnections: 2,
          authorize: (_) => authorized.future,
        ),
      );

      final statuses = [for (var i = 0; i < 5; i++) server.upgradeStatus()];
      await Future.any(statuses);
      authorized.complete();

      expect((await Future.wait(statuses))..sort(), [101, 101, 503, 503, 503]);
      expect(server.handler.activeConnections, 2);
      await _until(() => server.statuses.length == 3);
      expect(server.statuses, everyElement(503));
    });

    test('When the server starts to shut down meanwhile Then the client gets '
        '503', () async {
      final asked = Completer<void>();
      final authorized = Completer<void>();
      final server = await _Server.start(
        options: RpcWebSocketServerOptions(
          authorize: (_) {
            asked.complete();
            return authorized.future;
          },
        ),
      );

      final status = server.upgradeStatus();
      await asked.future;
      await server.handler.close(gracePeriod: Duration.zero);
      authorized.complete();

      expect(await status, HttpStatus.serviceUnavailable);
      expect(server.handler.activeConnections, 0);
    });
  });

  test('Given an authorizer that fails When a client connects Then it gets '
      '500, the error is reported and its slot is free again', () async {
    var fails = true;
    final server = await _Server.start(
      options: RpcWebSocketServerOptions(
        maxConnections: 1,
        authorize: (_) {
          if (fails) throw StateError('no database');
        },
      ),
    );

    expect(await server.upgradeStatus(), HttpStatus.internalServerError);
    expect(server.errors, [isA<StateError>()]);
    expect(server.statuses, [HttpStatus.internalServerError]);

    fails = false;
    expect(await server.upgradeStatus(), HttpStatus.switchingProtocols);
  });
}

Future<void> _until(bool Function() condition) async {
  final watch = Stopwatch()..start();
  while (!condition()) {
    if (watch.elapsed > const Duration(seconds: 2)) fail('Never happened.');
    await Future<void>.delayed(const Duration(milliseconds: 1));
  }
}

String _call(
  String id,
  String method, {
  RpcWebSocketCallKind kind = RpcWebSocketCallKind.unary,
}) => const RpcWebSocketFrameCodec().encode(
  RpcWebSocketCallFrame(id: id, kind: kind, method: method),
);

String _cancel(String id) =>
    const RpcWebSocketFrameCodec().encode(RpcWebSocketCancelFrame(id));

Object? _decode(Object? message) => jsonDecode(message! as String);

Future<Object?> _next(StreamIterator<Object?> frames) async {
  expect(await frames.moveNext().timeout(const Duration(seconds: 2)), isTrue);
  return frames.current;
}

RpcUnaryProcedure<Object?, Object?> _unary(
  String method,
  Future<Object?> Function() handler,
) => RpcUnaryProcedure(
  method: method,
  metadata: ProcedureMetadata(
    rpcMethod: method,
    controllerNamespace: 'test',
    methodName: method,
    outputTypeCode: 'Object?',
  ),
  decodeInput: (input) => input,
  encodeOutput: (output) => output,
  handler: (_, _) => handler(),
);

RpcStreamProcedure<Object?, Object?> _stream(
  String method,
  Stream<Object?> Function() events,
) => RpcStreamProcedure(
  method: method,
  metadata: ProcedureMetadata(
    rpcMethod: method,
    controllerNamespace: 'test',
    methodName: method,
    outputTypeCode: 'Object?',
    kind: RpcProcedureKind.serverStream,
  ),
  decodeInput: (input) => input,
  encodeOutput: (output) => output,
  handler: (_, _) => events(),
);

final class _Server {
  _Server._(this._server, this.handler, this.errors, this.statuses);

  final RpcHttpServer _server;
  final RpcWebSocketUpgradeHandler handler;

  /// What `onError` got.
  final List<Object> errors;

  /// The status of each finished request, from `onComplete`.
  final List<int> statuses;

  static Future<_Server> start({
    List<RegisteredRpcProcedure> procedures = const [],
    RpcWebSocketServerOptions options = const RpcWebSocketServerOptions(),
  }) async {
    final registry = RpcProcedureRegistry(procedures);
    final errors = <Object>[];
    final statuses = <int>[];
    final handler = RpcWebSocketUpgradeHandler(
      procedures: registry,
      options: options,
    );
    final server = await RpcHttpApp(
      procedures: registry,
      serverOptions: RpcHttpServerOptions(
        onError: (event) => errors.add(event.error),
        onComplete: (completion) => statuses.add(completion.statusCode),
      ),
      upgradeHandlers: [handler],
    ).listen(0, hostname: InternetAddress.loopbackIPv4.address);
    addTearDown(() => server.close(force: true));
    return _Server._(server, handler, errors, statuses);
  }

  /// The status an upgrade gets. An accepted connection stays open.
  Future<int> upgradeStatus() async {
    final socket = await Socket.connect(_server.address, _server.port);
    addTearDown(socket.destroy);
    socket.write(
      'GET /rpc/ws HTTP/1.1\r\n'
      'host: localhost\r\n'
      'connection: Upgrade\r\n'
      'upgrade: websocket\r\n'
      'sec-websocket-version: 13\r\n'
      'sec-websocket-key: dGhlIHNhbXBsZSBub25jZQ==\r\n'
      'sec-websocket-protocol: $rpcWebSocketSubprotocol\r\n\r\n',
    );
    final head = Completer<String>();
    socket.listen((bytes) {
      if (!head.isCompleted) head.complete(latin1.decode(bytes));
    });
    return int.parse((await head.future).split(' ')[1]);
  }

  Future<WebSocket> connect() async {
    final socket = await WebSocket.connect(
      'ws://${_server.address.address}:${_server.port}/rpc/ws',
      protocols: const [rpcWebSocketSubprotocol],
    );
    addTearDown(socket.close);
    return socket;
  }
}
