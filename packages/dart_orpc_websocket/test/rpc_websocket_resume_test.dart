import 'dart:async';
import 'dart:io';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:dart_orpc_websocket/dart_orpc_websocket.dart';
import 'package:test/test.dart';

const _codec = RpcWebSocketFrameCodec();

void main() {
  group('Given a resumable stream served over WebSocket', () {
    late RpcHttpServer server;
    late WebSocket socket;
    late StreamIterator<Object?> frames;

    setUp(() async {
      final procedures = RpcProcedureRegistry([
        _stream('feed.watch', cursorKey: 'seq', (context) async* {
          final after = int.parse(context.resumeCursor ?? '0');
          for (var seq = after + 1; seq <= 3; seq++) {
            yield {'seq': seq};
          }
        }),
        _stream('feed.broken', cursorKey: 'seq', (_) async* {
          yield {'other': 1};
        }),
        _stream('feed.plain', (_) async* {
          yield {'seq': 1};
        }),
      ]);
      server = await RpcHttpApp(
        procedures: procedures,
        upgradeHandlers: [RpcWebSocketUpgradeHandler(procedures: procedures)],
      ).listen(0, hostname: InternetAddress.loopbackIPv4.address);
      socket = await WebSocket.connect(
        'ws://${server.address.address}:${server.port}/rpc/ws',
        protocols: const [rpcWebSocketSubprotocol],
      );
      frames = StreamIterator(socket);
    });

    tearDown(() async {
      await socket.close();
      await server.close(force: true);
    });

    Future<RpcWebSocketFrame> nextFrame() async {
      expect(await frames.moveNext(), isTrue);
      return _codec.decode(frames.current);
    }

    void call(String method, {String? resumeAfter}) => socket.add(
      _codec.encode(
        RpcWebSocketCallFrame(
          id: '1',
          kind: RpcWebSocketCallKind.stream,
          method: method,
          resumeAfter: resumeAfter,
        ),
      ),
    );

    test(
      'When a call has no resumeAfter then every event carries its cursor',
      () async {
        call('feed.watch');

        for (final seq in [1, 2, 3]) {
          expect(
            (await nextFrame()).toJson(),
            RpcWebSocketNextFrame(
              id: '1',
              data: {'seq': seq},
              cursor: '$seq',
            ).toJson(),
          );
        }
        expect(await nextFrame(), isA<RpcWebSocketCompleteFrame>());
      },
    );

    test('When a call resumes after a cursor then the procedure continues after it', () async {
      call('feed.watch', resumeAfter: '2');

      final next = await nextFrame() as RpcWebSocketNextFrame;
      expect(next.cursor, '3');
      expect(await nextFrame(), isA<RpcWebSocketCompleteFrame>());
    });

    test('When an event lacks its cursor then the stream fails with an internal error', () async {
      call('feed.broken');

      final error = await nextFrame() as RpcWebSocketErrorFrame;
      expect(error.error.code, RpcErrorCode.internalError.wireName);
    });

    test('When a non-resumable stream is called with resumeAfter then it is rejected', () async {
      call('feed.plain', resumeAfter: '1');

      final error = await nextFrame() as RpcWebSocketErrorFrame;
      expect(error.error.code, RpcErrorCode.badRequest.wireName);
      expect(error.error.message, contains('not a resumable stream'));
    });

    test(
      'When a non-resumable stream is called then its events carry no cursor',
      () async {
        call('feed.plain');

        final next = await nextFrame() as RpcWebSocketNextFrame;
        expect(next.cursor, isNull);
      },
    );
  });
}

RpcStreamProcedure<Null, JsonObject> _stream(
  String method,
  Stream<JsonObject> Function(RpcContext context) handler, {
  String? cursorKey,
}) {
  final [namespace, name] = method.split('.');
  return RpcStreamProcedure<Null, JsonObject>(
    method: method,
    metadata: ProcedureMetadata(
      rpcMethod: method,
      controllerNamespace: namespace,
      methodName: name,
      outputTypeCode: 'JsonObject',
      kind: RpcProcedureKind.serverStream,
      resumeCursorKey: cursorKey,
    ),
    decodeInput: (_) => null,
    encodeOutput: (output) => output,
    handler: (context, _) => handler(context),
  );
}
