import 'dart:convert';
import 'dart:async';
import 'dart:io';

import 'package:dart_orpc_client/dart_orpc_client.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:test/test.dart';

void main() {
  group('Given a VM WebSocket RPC client transport', () {
    test('When the server returns an application error code then the call fails with that code', () async {
      const codec = RpcWebSocketFrameCodec();
      final endpoint = await _serveWebSocket((socket) {
        socket.listen((message) {
          final call = codec.decode(message) as RpcWebSocketCallFrame;
          socket.add(
            codec.encode(
              RpcWebSocketErrorFrame(
                id: call.id,
                error: const RpcErrorBody(
                  code: 'FUTURE_ERROR',
                  message: 'unknown',
                ),
              ),
            ),
          );
        });
      });
      final transport = await WebSocketRpcTransport.connect(endpoint);
      addTearDown(transport.close);

      await expectLater(
        transport.send(const RpcRequest(method: 'test.call')),
        throwsA(
          isA<RpcException>()
              .having(
                (error) => error.code.wireName,
                'wireName',
                'FUTURE_ERROR',
              )
              .having((error) => error.code.statusCode, 'statusCode', 500),
        ),
      );
      expect(transport.pendingCalls, 0);
    });

    test('When the server returns a malformed RPC error code then the call fails as a transport contract error', () async {
      const codec = RpcWebSocketFrameCodec();
      final endpoint = await _serveWebSocket((socket) {
        socket.listen((message) {
          final call = codec.decode(message) as RpcWebSocketCallFrame;
          socket.add(
            codec.encode(
              RpcWebSocketErrorFrame(
                id: call.id,
                error: const RpcErrorBody(
                  code: 'future error',
                  message: 'unknown',
                ),
              ),
            ),
          );
        });
      });
      final transport = await WebSocketRpcTransport.connect(endpoint);
      addTearDown(transport.close);

      await expectLater(
        transport.send(const RpcRequest(method: 'test.call')),
        throwsA(
          isA<RpcClientException>().having(
            (error) => error.message,
            'message',
            contains('malformed error code'),
          ),
        ),
      );
      expect(transport.pendingCalls, 0);
    });

    test('When the server sends malformed JSON then every pending call fails and the transport closes', () async {
      final endpoint = await _serveWebSocket((socket) {
        socket.listen((_) => socket.add('{'));
      });
      final transport = await WebSocketRpcTransport.connect(endpoint);
      addTearDown(transport.close);

      await expectLater(
        transport.send(const RpcRequest(method: 'test.call')),
        throwsA(isA<RpcClientException>()),
      );

      expect(transport.pendingCalls, 0);
      await expectLater(
        transport.send(const RpcRequest(method: 'test.again')),
        throwsA(isA<RpcClientException>()),
      );
    });

    test('When the server sends a client-only frame then the protocol fails every pending call', () async {
      const codec = RpcWebSocketFrameCodec();
      final endpoint = await _serveWebSocket((socket) {
        socket.listen((message) {
          final incoming = codec.decode(message) as RpcWebSocketCallFrame;
          socket.add(
            codec.encode(
              RpcWebSocketCallFrame(
                id: incoming.id,
                kind: RpcWebSocketCallKind.unary,
                method: 'invalid.server.call',
              ),
            ),
          );
        });
      });
      final transport = await WebSocketRpcTransport.connect(endpoint);
      addTearDown(transport.close);

      await expectLater(
        transport.send(const RpcRequest(method: 'test.call')),
        throwsA(
          isA<RpcClientException>().having(
            (error) => error.message,
            'message',
            contains('client-only frame'),
          ),
        ),
      );

      expect(transport.pendingCalls, 0);
    });

    test('When a stream receives a known RPC error then it preserves the server failure', () async {
      const codec = RpcWebSocketFrameCodec();
      final endpoint = await _serveWebSocket((socket) {
        socket.listen((message) {
          final incoming = codec.decode(message) as RpcWebSocketCallFrame;
          socket.add(
            codec.encode(
              RpcWebSocketErrorFrame(
                id: incoming.id,
                error: const RpcErrorBody(
                  code: 'FORBIDDEN',
                  message: 'Access denied.',
                ),
              ),
            ),
          );
        });
      });
      final transport = await WebSocketRpcTransport.connect(endpoint);
      addTearDown(transport.close);

      await expectLater(
        transport.subscribe(const RpcRequest(method: 'events.watch')),
        emitsError(
          isA<RpcException>()
              .having((error) => error.code, 'code', RpcErrorCode.forbidden)
              .having((error) => error.message, 'message', 'Access denied.'),
        ),
      );

      expect(transport.pendingCalls, 0);
    });

    test(
      'When a stream receives a unary result then the protocol closes safely',
      () async {
        const codec = RpcWebSocketFrameCodec();
        final endpoint = await _serveWebSocket((socket) {
          socket.listen((message) {
            final incoming = codec.decode(message) as RpcWebSocketCallFrame;
            socket.add(
              codec.encode(
                RpcWebSocketResultFrame(id: incoming.id, data: 'invalid'),
              ),
            );
          });
        });
        final transport = await WebSocketRpcTransport.connect(endpoint);
        addTearDown(transport.close);

        await expectLater(
          transport.subscribe(const RpcRequest(method: 'events.watch')),
          emitsError(
            isA<RpcClientException>().having(
              (error) => error.message,
              'message',
              contains('Unexpected result frame'),
            ),
          ),
        );

        expect(transport.pendingCalls, 0);
      },
    );

    test('When the socket disconnects then a pending call fails exactly once and is released', () async {
      final endpoint = await _serveWebSocket((socket) {
        socket.listen((_) => socket.close());
      });
      final transport = await WebSocketRpcTransport.connect(endpoint);
      addTearDown(transport.close);

      var failures = 0;
      try {
        await transport.send(const RpcRequest(method: 'test.call'));
        fail('The pending call should fail.');
      } on RpcClientException {
        failures++;
      }

      expect(failures, 1);
      expect(transport.pendingCalls, 0);
    });

    test('When a stream subscription is cancelled then the client sends one cancel frame', () async {
      const codec = RpcWebSocketFrameCodec();
      final cancelReceived = Completer<String>();
      final endpoint = await _serveWebSocket((socket) {
        socket.listen((message) {
          switch (codec.decode(message)) {
            case RpcWebSocketCallFrame(:final id):
              socket.add(
                codec.encode(
                  RpcWebSocketNextFrame(id: id, data: const {'value': 1}),
                ),
              );
            case RpcWebSocketCancelFrame(:final id):
              if (!cancelReceived.isCompleted) {
                cancelReceived.complete(id);
              }
            default:
              fail('Unexpected client frame.');
          }
        });
      });
      final transport = await WebSocketRpcTransport.connect(endpoint);
      addTearDown(transport.close);
      final firstEvent = Completer<void>();
      final subscription = transport
          .subscribe(const RpcRequest(method: 'events.watch'))
          .listen((_) => firstEvent.complete());

      await firstEvent.future.timeout(const Duration(seconds: 2));
      await subscription.cancel();

      expect(
        await cancelReceived.future.timeout(const Duration(seconds: 2)),
        '1',
      );
      expect(transport.pendingCalls, 0);
    });

    for (final (name, late) in [
      ('event', const RpcWebSocketNextFrame(id: '1', data: 2)),
      ('completion', const RpcWebSocketCompleteFrame('1')),
      (
        'error',
        const RpcWebSocketErrorFrame(
          id: '1',
          error: RpcErrorBody(code: 'CANCELLED', message: 'cancelled'),
        ),
      ),
    ]) {
      test('When its $name crosses the cancel of its stream then the other '
          'calls go on', () async {
        const codec = RpcWebSocketFrameCodec();
        final endpoint = await _serveWebSocket((socket) {
          socket.listen((message) {
            switch (codec.decode(message)) {
              case RpcWebSocketCallFrame(id: '1'):
                socket.add(
                  codec.encode(const RpcWebSocketNextFrame(id: '1', data: 1)),
                );
              case RpcWebSocketCancelFrame():
                socket
                  ..add(codec.encode(late))
                  ..add(
                    codec.encode(
                      const RpcWebSocketResultFrame(id: '2', data: 'ok'),
                    ),
                  );
              default:
            }
          });
        });
        final transport = await WebSocketRpcTransport.connect(endpoint);
        addTearDown(transport.close);

        final event = transport
            .subscribe(const RpcRequest(method: 'test.stream'))
            .first;
        final other = transport.send(const RpcRequest(method: 'test.call'));

        expect(await event, 1);
        expect(await other, 'ok');
        expect(transport.state, WebSocketConnectionState.connected);
      });
    }

    test('When close is called repeatedly then it is idempotent', () async {
      final endpoint = await _serveWebSocket((socket) {
        socket.listen((_) {});
      });
      final transport = await WebSocketRpcTransport.connect(endpoint);

      await Future.wait([transport.close(), transport.close()]);

      expect(transport.pendingCalls, 0);
      await expectLater(
        transport.send(const RpcRequest(method: 'test.call')),
        throwsA(isA<RpcClientException>()),
      );
    });

    test(
      'When the server does not negotiate dart-orpc.v1 then connection fails',
      () async {
        final endpoint = await _serveWebSocket(
          (socket) => socket.close(),
          negotiateProtocol: false,
        );

        await expectLater(
          WebSocketRpcTransport.connect(endpoint),
          throwsA(
            isA<RpcClientException>().having(
              (error) => error.message,
              'message',
              contains('did not negotiate'),
            ),
          ),
        );
      },
    );

    test('When the endpoint cannot connect then it fails clearly', () async {
      final unavailable = await ServerSocket.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      final port = unavailable.port;
      await unavailable.close();

      await expectLater(
        WebSocketRpcTransport.connect(
          Uri.parse(
            'ws://${InternetAddress.loopbackIPv4.address}:$port/rpc/ws',
          ),
        ),
        throwsA(
          isA<RpcClientException>().having(
            (error) => error.message,
            'message',
            contains('Failed to connect'),
          ),
        ),
      );
    });
  });
  group('Given a WebSocket server that returns error details', () {
    Future<WebSocketRpcTransport> connect(Object? details) async {
      const codec = RpcWebSocketFrameCodec();
      final endpoint = await _serveWebSocket((socket) {
        socket.listen((message) {
          final call = codec.decode(message) as RpcWebSocketCallFrame;
          socket.add(
            jsonEncode({
              'type': 'error',
              'id': call.id,
              'error': {
                'code': 'CONFLICT',
                'message': 'stale',
                'details': details,
              },
            }),
          );
        });
      });
      final transport = await WebSocketRpcTransport.connect(endpoint);
      addTearDown(transport.close);
      return transport;
    }

    test('When the details carry issues then they are typed', () async {
      final transport = await connect({
        'issues': [
          {
            'path': ['items', 0, 'name'],
            'code': 'futureCode',
            'message': 'name is required',
          },
          {'path': 'bad', 'code': 'c', 'message': 'skipped'},
          {
            'path': <Object?>[],
            'code': 'custom',
            'message': 'whole value failed',
          },
        ],
        'traceId': 'abc',
      });

      await expectLater(
        transport.send(const RpcRequest(method: 'item.update')),
        throwsA(
          isA<RpcException>().having(
            (error) => [
              for (final issue in error.validationIssues)
                (issue.path.join('.'), issue.code),
            ],
            'validationIssues',
            [('items.0.name', 'futureCode'), ('', 'custom')],
          ),
        ),
      );
    });

    test('When a unary call fails then the exception has details', () async {
      final transport = await connect({'version': 2});

      await expectLater(
        transport.send(const RpcRequest(method: 'item.update')),
        throwsA(
          isA<RpcException>()
              .having((error) => error.code, 'code', RpcErrorCode.conflict)
              .having((error) => error.details, 'details', {'version': 2}),
        ),
      );
    });

    test(
      'When a stream fails then the emitted exception has details',
      () async {
        final transport = await connect({'version': 2});

        await expectLater(
          transport.subscribe(const RpcRequest(method: 'item.watch')),
          emitsError(
            isA<RpcException>().having((error) => error.details, 'details', {
              'version': 2,
            }),
          ),
        );
      },
    );

    test(
      'When details are not an object then the call fails with null details',
      () async {
        final transport = await connect('not an object');

        await expectLater(
          transport.send(const RpcRequest(method: 'item.update')),
          throwsA(
            isA<RpcException>()
                .having((error) => error.code, 'code', RpcErrorCode.conflict)
                .having((error) => error.details, 'details', isNull),
          ),
        );
        await expectLater(
          transport.send(const RpcRequest(method: 'item.again')),
          throwsA(isA<RpcException>()),
        );
      },
    );
  });
}

Future<Uri> _serveWebSocket(
  void Function(WebSocket socket) onSocket, {
  bool negotiateProtocol = true,
}) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(() => server.close(force: true));
  server.listen((request) async {
    final socket = await WebSocketTransformer.upgrade(
      request,
      protocolSelector: negotiateProtocol
          ? (protocols) => protocols.contains(rpcWebSocketSubprotocol)
                ? rpcWebSocketSubprotocol
                : null
          : null,
    );
    onSocket(socket);
  });
  return Uri.parse('ws://${server.address.address}:${server.port}/rpc/ws');
}
