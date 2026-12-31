import 'dart:convert';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:test/test.dart';

void main() {
  group('Given a resumable stream served at the RPC endpoint', () {
    final handler = createRpcHttpHandler(
      procedures: RpcProcedureRegistry([
        _stream('feed.watch', cursorKey: 'seq'),
        _stream('feed.plain'),
      ]),
      sseHeartbeatInterval: Duration.zero,
    );

    Future<String> post(
      String path, {
      Object? body = const <String, Object?>{},
      String? lastEventId,
    }) async {
      final response = await handler(
        RpcHttpRequest(
          method: 'POST',
          path: path,
          headers: {
            'accept': 'text/event-stream',
            'content-type': 'application/json',
            'last-event-id': ?lastEventId,
          },
          body: jsonEncode(body),
        ),
      );
      return utf8.decodeStream(
        (response.content as RpcStreamingHttpBody).chunks,
      );
    }

    test(
      'When a client reads it at /rpc/{method} Then each event has its id',
      () async {
        expect(
          await post('/rpc/feed.watch'),
          startsWith('id: 1\ndata: {"seq":1}\n\nid: 2\ndata: {"seq":2}\n\n'),
        );
      },
    );

    test(
      'When a client sends Last-Event-ID to /rpc Then it continues after it',
      () async {
        expect(
          await post(
            '/rpc',
            body: {'method': 'feed.watch', 'input': null},
            lastEventId: '1',
          ),
          startsWith('id: 2\ndata: {"seq":2}\n\n'),
        );
      },
    );

    test('When the stream is not resumable Then events have no id', () async {
      expect(await post('/rpc/feed.plain'), isNot(contains('id:')));
    });
  });
}

RpcStreamProcedure<Object?, Map<String, Object?>> _stream(
  String method, {
  String? cursorKey,
}) => RpcStreamProcedure(
  method: method,
  metadata: ProcedureMetadata(
    rpcMethod: method,
    controllerNamespace: 'feed',
    methodName: method.split('.').last,
    outputTypeCode: 'JsonObject',
    kind: RpcProcedureKind.serverStream,
    resumeCursorKey: cursorKey,
  ),
  decodeInput: (value) => value,
  encodeOutput: (output) => output,
  handler: (context, _) async* {
    final after = int.parse(context.resumeCursor ?? '0');
    for (var seq = after + 1; seq <= 2; seq++) {
      yield {'seq': seq};
    }
  },
);
