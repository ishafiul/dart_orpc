import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:test/test.dart';

const _metadata = ProcedureMetadata(
  rpcMethod: 'events.watch',
  controllerNamespace: 'events',
  methodName: 'watch',
  outputTypeCode: 'int',
  kind: RpcProcedureKind.serverStream,
);

const _rest = 'GET /events HTTP/1.1\r\nhost: localhost\r\n\r\n';
const _rpc =
    'POST /rpc/events.watch HTTP/1.1\r\nhost: localhost\r\n'
    'accept: text/event-stream\r\ncontent-type: application/json\r\n'
    'content-length: 2\r\n\r\n{}';

void main() {
  // The server hears of the closed connection from the socket; without a
  // heartbeat, no write would find out.
  group('Given a quiet SSE stream without heartbeats', () {
    late RpcHttpServer server;
    late StreamController<int> source;
    late Completer<void> listened;
    late Completer<void> cancelled;

    setUp(() async {
      listened = Completer();
      cancelled = Completer();
      source = StreamController<int>(
        onListen: listened.complete,
        onCancel: cancelled.complete,
      );
      server = await RpcHttpApp(
        procedures: RpcProcedureRegistry([
          RpcStreamProcedure<Object?, int>(
            method: 'events.watch',
            metadata: _metadata,
            decodeInput: (raw) => raw,
            encodeOutput: (value) => value,
            handler: (_, _) => source.stream,
          ),
        ]),
        restRoutes: RestRouteRegistry([
          RestStreamRoute(path: '/events', handler: (_, _, _) => source.stream),
        ]),
        sseHeartbeatInterval: Duration.zero,
      ).listen(0, hostname: '127.0.0.1');
    });

    tearDown(() async {
      await server.close(force: true);
      if (!source.isClosed) await source.close();
    });

    for (final (name, request) in [('REST', _rest), ('RPC', _rpc)]) {
      for (final sendsEvent in [false, true]) {
        final when = sendsEvent ? 'after an event' : 'before any event';

        test('When the $name client leaves $when Then the stream is '
            'cancelled', () async {
          final client = await Socket.connect('127.0.0.1', server.port);
          final received = StreamIterator(client.cast<List<int>>());
          client.write(request);
          await listened.future.timeout(const Duration(seconds: 5));
          if (sendsEvent) {
            source.add(1);
            var text = '';
            while (!text.contains('data: 1') && await received.moveNext()) {
              text += utf8.decode(received.current);
            }
          }

          client.destroy();

          await cancelled.future.timeout(const Duration(seconds: 5));
        });
      }
    }
  });
}
