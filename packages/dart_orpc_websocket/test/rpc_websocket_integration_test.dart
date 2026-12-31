import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:dart_orpc_websocket/dart_orpc_websocket.dart';
import 'package:test/test.dart';

void main() {
  const environmentKey = RpcContextKey<String>('app.env');

  group('Given WebSocket RPC on an RpcHttpApp', () {
    late RpcHttpServer server;
    late WebSocketRpcTransport transport;
    var streamCancelled = false;

    setUp(() async {
      streamCancelled = false;
      final procedures = RpcProcedureRegistry([
        RpcUnaryProcedure<JsonObject, JsonObject>(
          method: 'math.double',
          metadata: const ProcedureMetadata(
            rpcMethod: 'math.double',
            controllerNamespace: 'math',
            methodName: 'doubleValue',
            outputTypeCode: 'JsonObject',
          ),
          decodeInput: (input) =>
              expectJsonObject(input, context: 'math.double input'),
          encodeOutput: (output) => output,
          handler: (_, input) => {'value': (input['value']! as int) * 2},
        ),
        RpcUnaryProcedure<Null, String>(
          method: 'context.env',
          metadata: const ProcedureMetadata(
            rpcMethod: 'context.env',
            controllerNamespace: 'context',
            methodName: 'env',
            outputTypeCode: 'String',
          ),
          decodeInput: (_) => null,
          encodeOutput: (output) => output,
          handler: (context, _) => context.requireBinding(environmentKey),
        ),
        RpcStreamProcedure<JsonObject, JsonObject>(
          method: 'counter.watch',
          metadata: const ProcedureMetadata(
            rpcMethod: 'counter.watch',
            controllerNamespace: 'counter',
            methodName: 'watch',
            outputTypeCode: 'JsonObject',
            kind: RpcProcedureKind.serverStream,
          ),
          decodeInput: (input) =>
              expectJsonObject(input, context: 'counter.watch input'),
          encodeOutput: (output) => output,
          handler: (_, input) {
            late StreamController<JsonObject> controller;
            Timer? timer;
            controller = StreamController<JsonObject>(
              onListen: () {
                final count = input['count']! as int;
                if (count < 0) {
                  var value = 0;
                  timer = Timer.periodic(
                    const Duration(milliseconds: 1),
                    (_) => controller.add({'value': value++}),
                  );
                  return;
                }
                final start = input['start'] as int? ?? 0;
                for (var value = 0; value < count; value++) {
                  controller.add({'value': start + value});
                }
                unawaited(controller.close());
              },
              onCancel: () {
                timer?.cancel();
                streamCancelled = true;
              },
            );
            return controller.stream;
          },
        ),
      ]);
      final app = RpcHttpApp(
        procedures: procedures,
        bindings: const RpcContextBindings.empty().withValue(
          environmentKey,
          'production',
        ),
        upgradeHandlers: [RpcWebSocketUpgradeHandler(procedures: procedures)],
      );
      server = await app.listen(
        0,
        hostname: InternetAddress.loopbackIPv4.address,
      );
      transport = await WebSocketRpcTransport.connect(
        Uri.parse('ws://${server.address.address}:${server.port}/rpc/ws'),
      );
    });

    tearDown(() async {
      await transport.close();
      await server.close(force: true);
    });

    test(
      'When a unary call is sent then it returns the correlated result',
      () async {
        final result = await transport.send(
          const RpcRequest(method: 'math.double', input: {'value': 21}),
        );

        expect(result, {'value': 42});
        expect(transport.pendingCalls, 0);
      },
    );

    test(
      'When app bindings are configured then WebSocket context receives them',
      () async {
        final result = await transport.send(
          const RpcRequest(method: 'context.env'),
        );

        expect(result, 'production');
      },
    );

    test('When a stream is subscribed then it emits ordered events', () async {
      final events = await transport
          .subscribe(
            const RpcRequest(method: 'counter.watch', input: {'count': 3}),
          )
          .toList();

      expect(events, [
        {'value': 0},
        {'value': 1},
        {'value': 2},
      ]);
      expect(transport.pendingCalls, 0);
    });

    test(
      'When unary calls are concurrent then results stay correlated',
      () async {
        final results = await Future.wait([
          for (var value = 0; value < 100; value++)
            transport.send(
              RpcRequest(method: 'math.double', input: {'value': value}),
            ),
        ]);

        expect(results, [
          for (var value = 0; value < 100; value++) {'value': value * 2},
        ]);
        expect(transport.pendingCalls, 0);
      },
    );

    test('When 32 streams emit 100 events concurrently then each stream preserves its own ordering', () async {
      final results = await Future.wait([
        for (var streamIndex = 0; streamIndex < 32; streamIndex++)
          transport
              .subscribe(
                RpcRequest(
                  method: 'counter.watch',
                  input: {'count': 100, 'start': streamIndex * 100},
                ),
              )
              .toList(),
      ]);

      expect(results, [
        for (var streamIndex = 0; streamIndex < 32; streamIndex++)
          [
            for (var value = 0; value < 100; value++)
              {'value': streamIndex * 100 + value},
          ],
      ]);
      expect(transport.pendingCalls, 0);
    });

    test('When call kinds do not match then each call fails without closing the connection', () async {
      await expectLater(
        transport.send(
          const RpcRequest(method: 'counter.watch', input: {'count': 1}),
        ),
        throwsA(
          isA<RpcException>().having(
            (error) => error.code,
            'code',
            RpcErrorCode.badRequest,
          ),
        ),
      );
      await expectLater(
        transport
            .subscribe(
              const RpcRequest(method: 'math.double', input: {'value': 1}),
            )
            .toList(),
        throwsA(
          isA<RpcException>().having(
            (error) => error.code,
            'code',
            RpcErrorCode.badRequest,
          ),
        ),
      );

      expect(
        await transport.send(
          const RpcRequest(method: 'math.double', input: {'value': 3}),
        ),
        {'value': 6},
      );
    });

    test(
      'When a stream subscription is cancelled then the source is cancelled',
      () async {
        final firstEvent = Completer<void>();
        final subscription = transport
            .subscribe(
              const RpcRequest(method: 'counter.watch', input: {'count': -1}),
            )
            .listen((_) {
              if (!firstEvent.isCompleted) {
                firstEvent.complete();
              }
            });

        await firstEvent.future.timeout(const Duration(seconds: 2));
        await subscription.cancel();
        await Future<void>.delayed(const Duration(milliseconds: 10));

        expect(streamCancelled, isTrue);
        expect(transport.pendingCalls, 0);
      },
    );

    test(
      'When a missing method is called then the connection remains usable',
      () async {
        await expectLater(
          transport.send(const RpcRequest(method: 'missing.method')),
          throwsA(
            isA<RpcException>().having(
              (error) => error.code,
              'code',
              RpcErrorCode.notFound,
            ),
          ),
        );

        expect(
          await transport.send(
            const RpcRequest(method: 'math.double', input: {'value': 2}),
          ),
          {'value': 4},
        );
      },
    );
  });

  group('Given a WebSocket endpoint requiring its protocol', () {
    test(
      'When a client omits the protocol then the upgrade is rejected',
      () async {
        final procedures = RpcProcedureRegistry(const []);
        final app = RpcHttpApp(
          procedures: procedures,
          upgradeHandlers: [RpcWebSocketUpgradeHandler(procedures: procedures)],
        );
        final server = await app.listen(
          0,
          hostname: InternetAddress.loopbackIPv4.address,
        );

        try {
          await expectLater(
            WebSocket.connect(
              'ws://${server.address.address}:${server.port}/rpc/ws',
            ),
            throwsA(anything),
          );
        } finally {
          await server.close(force: true);
        }
      },
    );
  });

  group('Given raw WebSocket protocol clients', () {
    test('When a malformed text frame is sent then the server closes with protocol error', () async {
      final fixture = await _startRawFixture();
      final socket = await _connectRaw(fixture.server);
      final subscription = socket.listen((_) {});
      addTearDown(subscription.cancel);

      socket.add('{');
      await socket.done.timeout(const Duration(seconds: 2));

      expect(socket.closeCode, WebSocketStatus.protocolError);
      await fixture.server.close(force: true);
    });

    test('When a client sends a server-only frame then the server closes with protocol error', () async {
      final fixture = await _startRawFixture();
      final socket = await _connectRaw(fixture.server);
      final subscription = socket.listen((_) {});
      addTearDown(subscription.cancel);

      socket.add(
        const RpcWebSocketFrameCodec().encode(
          const RpcWebSocketResultFrame(id: '1', data: null),
        ),
      );
      await socket.done.timeout(const Duration(seconds: 2));

      expect(socket.closeCode, WebSocketStatus.protocolError);
      await fixture.server.close(force: true);
    });

    test('When calls are observed then each names its client and upgrade '
        'request', () async {
      final observer = _RecordingObserver();
      final procedures = RpcProcedureRegistry(const []);
      final server = await RpcHttpApp(
        procedures: procedures,
        observer: observer,
        upgradeHandlers: [
          RpcWebSocketUpgradeHandler(
            procedures: procedures,
            observer: observer,
          ),
        ],
      ).listen(0, hostname: InternetAddress.loopbackIPv4.address);
      addTearDown(() => server.close(force: true));
      final socket = await WebSocket.connect(
        'ws://${server.address.address}:${server.port}/rpc/ws',
        protocols: const [rpcWebSocketSubprotocol],
      );
      addTearDown(socket.close);
      final frames = StreamIterator<Object?>(socket);
      const codec = RpcWebSocketFrameCodec();
      for (final id in ['1', '2']) {
        socket.add(
          codec.encode(
            RpcWebSocketCallFrame(
              id: id,
              kind: RpcWebSocketCallKind.unary,
              method: 'missing.method',
            ),
          ),
        );
        expect(await frames.moveNext(), isTrue);
      }

      final [upgrade, ...calls] = observer.starts;
      expect(upgrade.transport, RpcTransportKind.http);
      expect(upgrade.requestId, isNotEmpty);
      expect(calls, hasLength(2));
      for (final call in calls) {
        expect(call.transport, RpcTransportKind.webSocket);
        expect(call.requestId, upgrade.requestId);
        expect(call.remoteAddress, '127.0.0.1');
      }

      await socket.close();
      await server.close(force: true);
      expect(observer.ends.map((end) => end.route), contains('/rpc/ws'));
    });

    test(
      'When an observer is set then it sees each call start and end',
      () async {
        final observer = _RecordingObserver();
        final fixture = await _startRawFixture(observer: observer);
        final socket = await _connectRaw(fixture.server);
        final frames = StreamIterator(socket);
        addTearDown(frames.cancel);
        const codec = RpcWebSocketFrameCodec();

        socket.add(
          codec.encode(
            const RpcWebSocketCallFrame(
              id: '1',
              kind: RpcWebSocketCallKind.unary,
              method: 'echo.value',
              input: {'value': 1},
            ),
          ),
        );
        expect(await frames.moveNext(), isTrue);

        expect(fixture.upgradeHandler.activeConnections, 1);
        expect(observer.starts.single.rpcMethod, 'echo.value');
        expect(observer.starts.single.transport, RpcTransportKind.webSocket);
        expect(observer.starts.single.callId, '1');
        expect(observer.ends.single.streaming, isFalse);
        expect(observer.ends.single.failed, isFalse);

        await socket.close();
        await fixture.server.close(force: true);
      },
    );

    test(
      'When a binary frame is sent then the server closes with protocol error',
      () async {
        final fixture = await _startRawFixture();
        final socket = await _connectRaw(fixture.server);
        final subscription = socket.listen((_) {});
        addTearDown(subscription.cancel);

        socket.add(<int>[1, 2, 3]);
        await socket.done.timeout(const Duration(seconds: 2));

        expect(socket.closeCode, WebSocketStatus.protocolError);
        await fixture.server.close(force: true);
      },
    );

    test('When an active id is reused then the original call is cancelled and one conflict error is returned', () async {
      final fixture = await _startRawFixture();
      final socket = await _connectRaw(fixture.server);
      final frames = StreamIterator<Object?>(socket);
      const codec = RpcWebSocketFrameCodec();

      socket.add(
        codec.encode(
          const RpcWebSocketCallFrame(
            id: 'same',
            kind: RpcWebSocketCallKind.stream,
            method: 'events.forever',
          ),
        ),
      );
      expect(await frames.moveNext(), isTrue);
      expect(codec.decode(frames.current), isA<RpcWebSocketNextFrame>());

      socket.add(
        codec.encode(
          const RpcWebSocketCallFrame(
            id: 'same',
            kind: RpcWebSocketCallKind.unary,
            method: 'echo.value',
            input: {'value': 1},
          ),
        ),
      );
      expect(await frames.moveNext(), isTrue);
      final conflict = codec.decode(frames.current);

      expect(conflict, isA<RpcWebSocketErrorFrame>());
      expect(
        (conflict as RpcWebSocketErrorFrame).error.code,
        RpcErrorCode.conflict.wireName,
      );
      await fixture.cancelled.future.timeout(const Duration(seconds: 2));

      socket.add(
        codec.encode(
          const RpcWebSocketCallFrame(
            id: 'next',
            kind: RpcWebSocketCallKind.unary,
            method: 'echo.value',
            input: {'value': 7},
          ),
        ),
      );
      expect(await frames.moveNext(), isTrue);
      expect(codec.decode(frames.current).toJson(), {
        'type': 'result',
        'id': 'next',
        'data': {'value': 7},
      });

      await frames.cancel();
      await socket.close();
      await fixture.server.close(force: true);
    });

    test('When the server shuts down then active sockets close with going away and streams are cancelled', () async {
      final fixture = await _startRawFixture();
      final socket = await _connectRaw(fixture.server);
      const codec = RpcWebSocketFrameCodec();
      final frames = StreamIterator<Object?>(socket);
      addTearDown(frames.cancel);

      socket.add(
        codec.encode(
          const RpcWebSocketCallFrame(
            id: 'stream',
            kind: RpcWebSocketCallKind.stream,
            method: 'events.forever',
          ),
        ),
      );
      expect(
        await frames.moveNext().timeout(const Duration(seconds: 2)),
        isTrue,
      );

      await fixture.server.close(gracePeriod: Duration.zero);
      expect(
        await frames.moveNext().timeout(const Duration(seconds: 2)),
        isFalse,
      );
      await socket.done;

      expect(socket.closeCode, WebSocketStatus.goingAway);
      await fixture.cancelled.future.timeout(const Duration(seconds: 2));
    });

    test('When a connection finishes inside the grace period then shutdown drains without forcing it', () async {
      final fixture = await _startRawFixture();
      final socket = await _connectRaw(fixture.server);
      final subscription = socket.listen((_) {});
      addTearDown(subscription.cancel);

      final closing = fixture.server.close(
        gracePeriod: const Duration(seconds: 1),
      );
      await socket.close();
      await closing.timeout(const Duration(seconds: 2));

      expect(socket.closeCode, isNot(WebSocketStatus.goingAway));
    });

    test(
      'When draining begins then existing sockets reject new calls',
      () async {
        const codec = RpcWebSocketFrameCodec();
        final fixture = await _startRawFixture();
        final socket = await _connectRaw(fixture.server);
        final frames = StreamIterator<Object?>(socket);
        addTearDown(frames.cancel);

        final closing = fixture.upgradeHandler.close(
          gracePeriod: const Duration(milliseconds: 100),
        );
        socket.add(
          codec.encode(
            const RpcWebSocketCallFrame(
              id: 'after-drain',
              kind: RpcWebSocketCallKind.unary,
              method: 'echo.value',
              input: {'value': 1},
            ),
          ),
        );

        expect(
          await frames.moveNext().timeout(const Duration(seconds: 2)),
          isTrue,
        );
        final error = codec.decode(frames.current) as RpcWebSocketErrorFrame;
        expect(error.id, 'after-drain');
        expect(error.error.code, 'CANCELLED');
        await closing.timeout(const Duration(seconds: 2));
      },
    );

    test('When a custom path is normalized then upgrades match with or without edge slashes', () async {
      final fixture = await _startRawFixture(
        options: const RpcWebSocketServerOptions(path: 'custom/ws/'),
      );
      final socket = await WebSocket.connect(
        'ws://${fixture.server.address.address}:${fixture.server.port}/custom/ws',
        protocols: const [rpcWebSocketSubprotocol],
      );
      addTearDown(socket.close);

      expect(socket.protocol, rpcWebSocketSubprotocol);
    });

    test(
      'When the connection limit is reached then another upgrade is rejected',
      () async {
        final fixture = await _startRawFixture(
          options: const RpcWebSocketServerOptions(maxConnections: 1),
        );
        final first = await _connectRaw(fixture.server);

        await expectLater(_connectRaw(fixture.server), throwsA(anything));

        final rejected = await _requestUpgrade(fixture.server);
        expect(rejected.statusCode, HttpStatus.serviceUnavailable);
        expect(
          jsonDecode(await utf8.decodeStream(rejected)),
          RpcException.unavailable('WebSocket connection limit reached.')
              .toResponse()
              .toJson(),
        );

        await first.close();
        await fixture.server.close(force: true);
      },
    );

    test(
      'draining upgrades return the shared UNAVAILABLE code for HTTP 503',
      () async {
        final fixture = await _startRawFixture();
        await fixture.upgradeHandler.close(gracePeriod: Duration.zero);
        final response = await _requestUpgrade(fixture.server);
        expect(response.statusCode, HttpStatus.serviceUnavailable);
        expect(
          jsonDecode(await utf8.decodeStream(response)),
          RpcException.unavailable('Server draining.').toResponse().toJson(),
        );
      },
    );

    test('When the active call limit is reached then only the additional call is rejected', () async {
      final fixture = await _startRawFixture(
        options: const RpcWebSocketServerOptions(
          maxActiveCallsPerConnection: 1,
        ),
      );
      final transport = await WebSocketRpcTransport.connect(
        Uri.parse(
          'ws://${fixture.server.address.address}:${fixture.server.port}/rpc/ws',
        ),
      );
      addTearDown(transport.close);
      final firstEvent = Completer<void>();
      final subscription = transport
          .subscribe(const RpcRequest(method: 'events.forever'))
          .listen((_) => firstEvent.complete());
      addTearDown(subscription.cancel);
      await firstEvent.future.timeout(const Duration(seconds: 2));

      await expectLater(
        transport.send(
          const RpcRequest(method: 'echo.value', input: {'value': 1}),
        ),
        throwsA(
          isA<RpcException>().having(
            (error) => error.code,
            'code',
            RpcErrorCode.resourceExhausted,
          ),
        ),
      );

      await subscription.cancel();
      expect(transport.pendingCalls, 0);
    });

    test('When a stream event exceeds its call buffer then that call fails with resource exhausted', () async {
      final fixture = await _startRawFixture(
        options: const RpcWebSocketServerOptions(maxBufferedBytesPerCall: 100),
      );
      final transport = await WebSocketRpcTransport.connect(
        Uri.parse(
          'ws://${fixture.server.address.address}:${fixture.server.port}/rpc/ws',
        ),
      );
      addTearDown(transport.close);

      await expectLater(
        transport
            .subscribe(const RpcRequest(method: 'events.forever'))
            .toList(),
        throwsA(
          isA<RpcException>().having(
            (error) => error.code,
            'code',
            RpcErrorCode.resourceExhausted,
          ),
        ),
      );

      expect(transport.pendingCalls, 0);
      expect(
        await transport.send(
          const RpcRequest(method: 'echo.value', input: {'value': 2}),
        ),
        {'value': 2},
      );
    });

    test('When an upgrade authorizer rejects then its RPC code is preserved in the HTTP response', () async {
      final fixture = await _startRawFixture(
        options: RpcWebSocketServerOptions(
          authorize: (_) => throw RpcException.forbidden('denied'),
        ),
      );
      final client = HttpClient();
      final request = await client.getUrl(
        Uri.parse(
          'http://${fixture.server.address.address}:${fixture.server.port}/rpc/ws',
        ),
      );
      request.headers
        ..set(HttpHeaders.connectionHeader, 'Upgrade')
        ..set(HttpHeaders.upgradeHeader, 'websocket')
        ..set('sec-websocket-version', '13')
        ..set('sec-websocket-key', base64.encode(List<int>.filled(16, 1)))
        ..set('sec-websocket-protocol', rpcWebSocketSubprotocol);

      final response = await request.close();
      final body = await utf8.decodeStream(response);

      expect(response.statusCode, HttpStatus.forbidden);
      expect(
        jsonDecode(body),
        RpcException.forbidden('denied').toResponse().toJson(),
      );
      client.close(force: true);
      await fixture.server.close(force: true);
    });
  });
  group('Given WebSocket calls that fail with non-RPC errors', () {
    late List<RpcHttpErrorEvent> events;
    late WebSocket socket;
    late StreamIterator<Object?> frames;
    const codec = RpcWebSocketFrameCodec();

    setUp(() async {
      events = [];
      final fixture = await _startRawFixture(onError: events.add);
      socket = await _connectRaw(fixture.server);
      frames = StreamIterator<Object?>(socket);
      addTearDown(frames.cancel);
    });

    Future<RpcWebSocketFrame> call(
      String id,
      RpcWebSocketCallKind kind,
      String method,
    ) async {
      socket.add(
        codec.encode(RpcWebSocketCallFrame(id: id, kind: kind, method: method)),
      );
      expect(await frames.moveNext(), isTrue);
      return codec.decode(frames.current);
    }

    test(
      'When a unary call throws then the client gets INTERNAL_ERROR',
      () async {
        final frame = await call(
          'u1',
          RpcWebSocketCallKind.unary,
          'boom.unary',
        );

        expect(
          (frame as RpcWebSocketErrorFrame).error.code,
          RpcErrorCode.internalError.wireName,
        );
      },
    );

    test(
      'When a unary call throws then onError gets a WebSocket event',
      () async {
        await call('u1', RpcWebSocketCallKind.unary, 'boom.unary');

        expect(events, hasLength(1));
        expect(events.single.error, isA<StateError>());
        expect(events.single.transport, RpcTransportKind.webSocket);
        expect(events.single.rpcMethod, 'boom.unary');
        expect(events.single.callId, 'u1');
        expect(events.single.request.path, '/rpc/ws');
      },
    );

    for (final (kind, method) in [
      (RpcWebSocketCallKind.unary, 'invalid.unary'),
      (RpcWebSocketCallKind.stream, 'invalid.stream'),
    ]) {
      test(
        'When $method output fails validation then the client gets a generic '
        'error and onError gets the diagnostic',
        () async {
          final frame = await call('v1', kind, method);

          final error = (frame as RpcWebSocketErrorFrame).error;
          expect(error.code, RpcErrorCode.internalError.wireName);
          expect(error.message, 'Internal server error.');
          expect(error.details, isNull);
          expect(events, hasLength(1));
          final reported = events.single.error as RpcException;
          expect(reported.message, 'Internal server error.');
          expect(
            reported.diagnostic,
            isA<RpcOutputValidationDiagnostic>().having(
              (diagnostic) => diagnostic.method,
              'method',
              method,
            ),
          );
          expect(events.single.rpcMethod, method);
          expect(events.single.callId, 'v1');
        },
      );
    }

    test('When a stream fails then onError gets a WebSocket event', () async {
      final frame = await call(
        's1',
        RpcWebSocketCallKind.stream,
        'boom.stream',
      );

      expect(frame, isA<RpcWebSocketErrorFrame>());
      expect(events, hasLength(1));
      expect(events.single.error, isA<StateError>());
      expect(events.single.rpcMethod, 'boom.stream');
      expect(events.single.callId, 's1');
    });

    test(
      'When two calls fail on one connection then both are reported',
      () async {
        await call('u1', RpcWebSocketCallKind.unary, 'boom.unary');
        await call('u2', RpcWebSocketCallKind.unary, 'boom.unary');

        expect(events.map((event) => event.callId), ['u1', 'u2']);
      },
    );
  });
  group('Given WebSocket calls that fail with error details', () {
    late List<RpcHttpErrorEvent> events;
    late WebSocket socket;
    late StreamIterator<Object?> frames;
    const codec = RpcWebSocketFrameCodec(maxFrameBytes: 1024);

    setUp(() async {
      events = [];
      final fixture = await _startRawFixture(
        options: const RpcWebSocketServerOptions(maxFrameBytes: 1024),
        onError: events.add,
      );
      socket = await _connectRaw(fixture.server);
      frames = StreamIterator<Object?>(socket);
      addTearDown(frames.cancel);
    });

    Future<JsonObject> call(
      String id,
      RpcWebSocketCallKind kind,
      String method, [
      Object? input,
    ]) async {
      socket.add(
        codec.encode(
          RpcWebSocketCallFrame(
            id: id,
            kind: kind,
            method: method,
            input: input,
          ),
        ),
      );
      expect(await frames.moveNext(), isTrue);
      return jsonDecode(frames.current as String) as JsonObject;
    }

    test('When a unary call fails then the error frame has details', () async {
      final frame = await call(
        'u1',
        RpcWebSocketCallKind.unary,
        'details.unary',
        {'kind': 'small'},
      );

      expect(frame, {
        'type': 'error',
        'id': 'u1',
        'error': {
          'code': 'CONFLICT',
          'message': 'Version conflict.',
          'details': {'version': 2},
        },
      });
    });

    test('When a stream fails then the error frame has details', () async {
      final frame = await call(
        's1',
        RpcWebSocketCallKind.stream,
        'details.stream',
      );

      expect((frame['error'] as JsonObject)['details'], {'version': 2});
    });

    test(
      'When the error frame is too large then it is re-sent without details',
      () async {
        final frame = await call(
          'big',
          RpcWebSocketCallKind.unary,
          'details.unary',
          {'kind': 'large'},
        );

        expect(frame['error'], {
          'code': 'CONFLICT',
          'message': 'Version conflict.',
        });
      },
    );

    test(
      'When the error frame is too large then the connection keeps working',
      () async {
        await call('big', RpcWebSocketCallKind.unary, 'details.unary', {
          'kind': 'large',
        });
        final next = await call(
          'next',
          RpcWebSocketCallKind.unary,
          'echo.value',
          {'value': 7},
        );

        expect(next, {
          'type': 'result',
          'id': 'next',
          'data': {'value': 7},
        });
      },
    );

    test(
      'When the error frame is too large then the drop is reported',
      () async {
        await call('big', RpcWebSocketCallKind.unary, 'details.unary', {
          'kind': 'large',
        });

        expect(events, hasLength(1));
        expect(events.single.error, isA<RpcErrorDetailsEncodingException>());
        expect(events.single.transport, RpcTransportKind.webSocket);
        expect(events.single.rpcMethod, 'details.unary');
        expect(events.single.callId, 'big');
      },
    );

    test('When validation issues are too large then they are dropped and the '
        'message is kept', () async {
      final frame = await call(
        'issues',
        RpcWebSocketCallKind.unary,
        'issues.unary',
        {'kind': 'many'},
      );

      expect(frame['id'], 'issues');
      expect(frame['error'], {
        'code': 'BAD_REQUEST',
        'message': 'Invalid input.',
      });
      expect(events.single.error, isA<RpcErrorDetailsEncodingException>());
    });

    test('When validation issues and their message are too large then a short '
        'error frame is sent', () async {
      final frame = await call(
        'issuesLong',
        RpcWebSocketCallKind.unary,
        'issues.unary',
        {'kind': 'longMessage'},
      );

      expect(frame['error'], {
        'code': 'BAD_REQUEST',
        'message': 'RPC error exceeded the WebSocket frame size limit.',
      });
    });

    test(
      'When even the message is too large then a short error frame is sent',
      () async {
        final frame = await call(
          'long',
          RpcWebSocketCallKind.unary,
          'details.unary',
          {'kind': 'longMessage'},
        );

        expect(frame['id'], 'long');
        expect(frame['error'], {
          'code': 'CONFLICT',
          'message': 'RPC error exceeded the WebSocket frame size limit.',
        });
      },
    );

    test(
      'When even the message is too large then the connection keeps working',
      () async {
        await call('long', RpcWebSocketCallKind.unary, 'details.unary', {
          'kind': 'longMessage',
        });
        final next = await call(
          'next',
          RpcWebSocketCallKind.unary,
          'echo.value',
          {'value': 7},
        );

        expect(next['type'], 'result');
      },
    );

    test(
      'When even the message is too large then the failure is reported',
      () async {
        await call('long', RpcWebSocketCallKind.unary, 'details.unary', {
          'kind': 'longMessage',
        });

        expect(events.map((event) => event.error), [
          isA<RpcErrorDetailsEncodingException>(),
          isA<RpcWebSocketProtocolException>(),
        ]);
        expect(events.map((event) => event.callId), everyElement('long'));
      },
    );

    test(
      'When a stream message is too large then the call is cleaned up',
      () async {
        final frame = await call(
          's1',
          RpcWebSocketCallKind.stream,
          'details.longStream',
        );
        final reused = await call(
          's1',
          RpcWebSocketCallKind.unary,
          'echo.value',
          {'value': 1},
        );

        expect((frame['error'] as JsonObject)['code'], 'CONFLICT');
        expect(reused['type'], 'result');
      },
    );

    test(
      'When details cannot be encoded then the frame keeps the code',
      () async {
        final frame = await call(
          'o1',
          RpcWebSocketCallKind.unary,
          'details.unary',
          {'kind': 'opaque'},
        );

        expect(frame['error'], {
          'code': 'CONFLICT',
          'message': 'Version conflict.',
        });
        expect(events.single.error, isA<RpcErrorDetailsEncodingException>());
        expect(events.single.callId, 'o1');
      },
    );
  });
  group('Given maxFrameBytes', () {
    test(
      'When a client sends a larger message then the server closes with 1009 '
      'before Dart decodes it',
      () async {
        final events = <RpcHttpErrorEvent>[];
        final fixture = await _startRawFixture(
          options: const RpcWebSocketServerOptions(maxFrameBytes: 1024),
          onError: events.add,
        );
        final socket = await _connectRaw(fixture.server);
        final subscription = socket.listen((_) {});
        addTearDown(subscription.cancel);

        socket.add('x' * 1025);
        await socket.done.timeout(const Duration(seconds: 2));

        expect(socket.closeCode, WebSocketStatus.messageTooBig);
        expect(events, isEmpty);
      },
    );

    test(
      'When a client sends a message at the limit then it is decoded',
      () async {
        final events = <RpcHttpErrorEvent>[];
        final fixture = await _startRawFixture(
          options: const RpcWebSocketServerOptions(maxFrameBytes: 1024),
          onError: events.add,
        );
        final socket = await _connectRaw(fixture.server);
        final subscription = socket.listen((_) {});
        addTearDown(subscription.cancel);

        socket.add('x' * 1024);
        await socket.done.timeout(const Duration(seconds: 2));

        expect(socket.closeCode, WebSocketStatus.protocolError);
      },
    );
  });

  group('Given a frame limit too small for any error frame', () {
    test(
      'When a call fails then the connection closes with a policy violation',
      () async {
        final events = <RpcHttpErrorEvent>[];
        final fixture = await _startRawFixture(
          options: const RpcWebSocketServerOptions(maxFrameBytes: 100),
          onError: events.add,
        );
        final socket = await _connectRaw(fixture.server);
        final subscription = socket.listen((_) {});
        addTearDown(subscription.cancel);
        const codec = RpcWebSocketFrameCodec(maxFrameBytes: 100);

        socket.add(
          codec.encode(
            const RpcWebSocketCallFrame(
              id: 'x',
              kind: RpcWebSocketCallKind.unary,
              method: 'details.unary',
              input: {'kind': 'longMessage'},
            ),
          ),
        );
        await socket.done.timeout(const Duration(seconds: 2));

        expect(socket.closeCode, WebSocketStatus.policyViolation);
        expect(events.last.error, isA<RpcWebSocketProtocolException>());
      },
    );
  });
}

/// What the luthor bridge throws when [method]'s output fails validation.
RpcException _outputValidationFailure(String method) => RpcException(
  code: RpcErrorCode.internalError,
  message: 'Internal server error.',
  diagnostic: RpcOutputValidationDiagnostic(
    method: method,
    issues: [
      RpcValidationIssue(
        path: ['secret'],
        code: 'tooLong',
        message: 'secret must be at most 3 characters long',
      ),
    ],
  ),
);

Future<_RawFixture> _startRawFixture({
  RpcWebSocketServerOptions options = const RpcWebSocketServerOptions(),
  RpcObserver? observer,
  void Function(RpcHttpErrorEvent event)? onError,
}) async {
  final cancelled = Completer<void>();
  final procedures = RpcProcedureRegistry([
    RpcUnaryProcedure<JsonObject, JsonObject>(
      method: 'echo.value',
      metadata: const ProcedureMetadata(
        rpcMethod: 'echo.value',
        controllerNamespace: 'echo',
        methodName: 'value',
        outputTypeCode: 'JsonObject',
      ),
      decodeInput: (input) => expectJsonObject(input, context: 'echo input'),
      encodeOutput: (output) => output,
      handler: (_, input) => input,
    ),
    RpcUnaryProcedure<Null, JsonObject>(
      method: 'boom.unary',
      metadata: const ProcedureMetadata(
        rpcMethod: 'boom.unary',
        controllerNamespace: 'boom',
        methodName: 'unary',
        outputTypeCode: 'JsonObject',
      ),
      decodeInput: (_) => null,
      encodeOutput: (output) => output,
      handler: (_, _) => throw StateError('unary failed'),
    ),
    RpcUnaryProcedure<Null, JsonObject>(
      method: 'invalid.unary',
      metadata: const ProcedureMetadata(
        rpcMethod: 'invalid.unary',
        controllerNamespace: 'invalid',
        methodName: 'unary',
        outputTypeCode: 'JsonObject',
      ),
      decodeInput: (_) => null,
      encodeOutput: (_) => throw _outputValidationFailure('invalid.unary'),
      handler: (_, _) => {'secret': 'hidden'},
    ),
    RpcStreamProcedure<Null, JsonObject>(
      method: 'invalid.stream',
      metadata: const ProcedureMetadata(
        rpcMethod: 'invalid.stream',
        controllerNamespace: 'invalid',
        methodName: 'stream',
        outputTypeCode: 'JsonObject',
        kind: RpcProcedureKind.serverStream,
      ),
      decodeInput: (_) => null,
      encodeOutput: (_) => throw _outputValidationFailure('invalid.stream'),
      handler: (_, _) => Stream.value({'secret': 'hidden'}),
    ),
    RpcUnaryProcedure<JsonObject, JsonObject>(
      method: 'details.unary',
      metadata: const ProcedureMetadata(
        rpcMethod: 'details.unary',
        controllerNamespace: 'details',
        methodName: 'unary',
        outputTypeCode: 'JsonObject',
      ),
      decodeInput: (input) => expectJsonObject(input, context: 'input'),
      encodeOutput: (output) => output,
      handler: (_, input) => throw RpcException.conflict(
        input['kind'] == 'longMessage' ? 'm' * 2048 : 'Version conflict.',
        details: switch (input['kind']) {
          'large' => {'blob': 'x' * 4096},
          'opaque' => {'opaque': Object()},
          _ => {'version': 2},
        },
      ),
    ),
    RpcUnaryProcedure<JsonObject, JsonObject>(
      method: 'issues.unary',
      metadata: const ProcedureMetadata(
        rpcMethod: 'issues.unary',
        controllerNamespace: 'issues',
        methodName: 'unary',
        outputTypeCode: 'JsonObject',
      ),
      decodeInput: (input) => expectJsonObject(input, context: 'input'),
      encodeOutput: (output) => output,
      handler: (_, input) => throw RpcException.badRequest(
        input['kind'] == 'longMessage' ? 'm' * 2048 : 'Invalid input.',
        details: rpcValidationIssueDetails([
          for (var index = 0; index < 100; index++)
            RpcValidationIssue(
              path: ['items', index, 'name'],
              code: 'required',
              message: 'name is required',
            ),
        ]),
      ),
    ),
    RpcStreamProcedure<Null, JsonObject>(
      method: 'details.stream',
      metadata: const ProcedureMetadata(
        rpcMethod: 'details.stream',
        controllerNamespace: 'details',
        methodName: 'stream',
        outputTypeCode: 'JsonObject',
        kind: RpcProcedureKind.serverStream,
      ),
      decodeInput: (_) => null,
      encodeOutput: (output) => output,
      handler: (_, _) => Stream<JsonObject>.error(
        RpcException.conflict('Version conflict.', details: {'version': 2}),
      ),
    ),
    RpcStreamProcedure<Null, JsonObject>(
      method: 'details.longStream',
      metadata: const ProcedureMetadata(
        rpcMethod: 'details.longStream',
        controllerNamespace: 'details',
        methodName: 'longStream',
        outputTypeCode: 'JsonObject',
        kind: RpcProcedureKind.serverStream,
      ),
      decodeInput: (_) => null,
      encodeOutput: (output) => output,
      handler: (_, _) => Stream<JsonObject>.error(
        RpcException.conflict('m' * 2048, details: {'version': 2}),
      ),
    ),
    RpcStreamProcedure<Null, JsonObject>(
      method: 'boom.stream',
      metadata: const ProcedureMetadata(
        rpcMethod: 'boom.stream',
        controllerNamespace: 'boom',
        methodName: 'stream',
        outputTypeCode: 'JsonObject',
        kind: RpcProcedureKind.serverStream,
      ),
      decodeInput: (_) => null,
      encodeOutput: (output) => output,
      handler: (_, _) => Stream<JsonObject>.error(StateError('stream failed')),
    ),
    RpcStreamProcedure<Null, JsonObject>(
      method: 'events.forever',
      metadata: const ProcedureMetadata(
        rpcMethod: 'events.forever',
        controllerNamespace: 'events',
        methodName: 'forever',
        outputTypeCode: 'JsonObject',
        kind: RpcProcedureKind.serverStream,
      ),
      decodeInput: (_) => null,
      encodeOutput: (output) => output,
      handler: (_, _) {
        late StreamController<JsonObject> controller;
        controller = StreamController<JsonObject>(
          onListen: () => controller.add({'value': 'x' * 256}),
          onCancel: () {
            if (!cancelled.isCompleted) {
              cancelled.complete();
            }
          },
        );
        return controller.stream;
      },
    ),
  ]);
  final upgradeHandler = RpcWebSocketUpgradeHandler(
    procedures: procedures,
    options: options,
    observer: observer,
  );
  final app = RpcHttpApp(
    procedures: procedures,
    serverOptions: RpcHttpServerOptions(onError: onError),
    upgradeHandlers: [upgradeHandler],
  );
  final server = await app.listen(
    0,
    hostname: InternetAddress.loopbackIPv4.address,
  );
  addTearDown(() => server.close(force: true));
  return _RawFixture(server, cancelled, upgradeHandler);
}

Future<WebSocket> _connectRaw(RpcHttpServer server) async {
  final socket = await WebSocket.connect(
    'ws://${server.address.address}:${server.port}/rpc/ws',
    protocols: const [rpcWebSocketSubprotocol],
  );
  addTearDown(socket.close);
  return socket;
}

Future<HttpClientResponse> _requestUpgrade(RpcHttpServer server) async {
  final client = HttpClient();
  addTearDown(() => client.close(force: true));
  final request = await client.getUrl(
    Uri.parse('http://${server.address.address}:${server.port}/rpc/ws'),
  );
  request.headers
    ..set(HttpHeaders.connectionHeader, 'Upgrade')
    ..set(HttpHeaders.upgradeHeader, 'websocket')
    ..set('sec-websocket-version', '13')
    ..set('sec-websocket-key', base64.encode(List<int>.filled(16, 1)))
    ..set('sec-websocket-protocol', rpcWebSocketSubprotocol);
  return request.close();
}

final class _RawFixture {
  const _RawFixture(this.server, this.cancelled, this.upgradeHandler);

  final RpcHttpServer server;
  final Completer<void> cancelled;
  final RpcWebSocketUpgradeHandler upgradeHandler;
}

final class _RecordingObserver implements RpcObserver {
  final List<RpcObservedCallStart> starts = [];
  final List<RpcObservedCallEnd> ends = [];

  @override
  RpcCallObservation startCall(RpcObservedCallStart start) {
    starts.add(start);
    return _RecordingObservation(ends);
  }

  @override
  void serverStarted(RpcObservedServer server) {}

  @override
  void serverStopped(RpcObservedServer server) {}

  @override
  Future<void> close() async {}
}

final class _RecordingObservation implements RpcCallObservation {
  _RecordingObservation(this._ends);

  final List<RpcObservedCallEnd> _ends;

  @override
  void identify(String rpcMethod) {}

  @override
  void recordError(Object error, StackTrace stackTrace) {}

  @override
  void end(RpcObservedCallEnd end) => _ends.add(end);
}
