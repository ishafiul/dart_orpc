import 'dart:convert';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_client/dart_orpc_client.dart';
import 'package:test/test.dart';

void main() {
  group('Given the dart-orpc WebSocket frame codec', () {
    const codec = RpcWebSocketFrameCodec();
    final frames = <RpcWebSocketFrame>[
      const RpcWebSocketCallFrame(
        id: '1',
        kind: RpcWebSocketCallKind.unary,
        method: 'user.get',
        input: {'id': '1'},
      ),
      const RpcWebSocketCancelFrame('1'),
      const RpcWebSocketResultFrame(id: '1', data: {'id': '1'}),
      const RpcWebSocketNextFrame(id: '1', data: {'id': '1'}),
      const RpcWebSocketCallFrame(
        id: '3',
        kind: RpcWebSocketCallKind.stream,
        method: 'todo.watch',
        resumeAfter: '41',
      ),
      const RpcWebSocketNextFrame(id: '3', data: {'seq': 42}, cursor: '42'),
      const RpcWebSocketCompleteFrame('1'),
      const RpcWebSocketCallFrame(
        id: '4',
        kind: RpcWebSocketCallKind.clientStream,
        method: 'math.sum',
      ),
      const RpcWebSocketCallFrame(
        id: '5',
        kind: RpcWebSocketCallKind.bidiStream,
        method: 'chat.talk',
      ),
      const RpcWebSocketPullFrame(id: '4', count: 16),
      const RpcWebSocketSendFrame(id: '4', data: {'n': 1}),
      const RpcWebSocketSendFrame(id: '4'),
      const RpcWebSocketEndFrame('4'),
      const RpcWebSocketErrorFrame(
        id: '1',
        error: RpcErrorBody(code: 'NOT_FOUND', message: 'missing'),
      ),
      const RpcWebSocketErrorFrame(
        id: '2',
        error: RpcErrorBody(
          code: 'CONFLICT',
          message: 'stale',
          details: {
            'version': 2,
            'fields': ['name'],
          },
        ),
      ),
    ];

    test('When valid frames round-trip then their JSON remains stable', () {
      for (final frame in frames) {
        final decoded = codec.decode(codec.encode(frame));
        expect(decoded.toJson(), frame.toJson());
      }
    });

    test('When a frame has no cursor fields then its JSON omits them', () {
      expect(const RpcWebSocketNextFrame(id: '1', data: 1).toJson(), {
        'type': 'next',
        'id': '1',
        'data': 1,
      });
      expect(
        const RpcWebSocketCallFrame(
          id: '1',
          kind: RpcWebSocketCallKind.stream,
          method: 'a.b',
        ).toJson().containsKey('resumeAfter'),
        isFalse,
      );
    });

    test(
      'When a cursor field is empty or not a string then decoding fails',
      () {
        for (final cursor in <Object?>['', 42]) {
          expect(
            () => codec.decode(
              jsonEncode({
                'type': 'next',
                'id': '1',
                'data': 1,
                'cursor': cursor,
              }),
            ),
            throwsA(isA<RpcWebSocketProtocolException>()),
          );
          expect(
            () => codec.decode(
              jsonEncode({
                'type': 'call',
                'id': '1',
                'kind': 'stream',
                'method': 'a.b',
                'resumeAfter': cursor,
              }),
            ),
            throwsA(isA<RpcWebSocketProtocolException>()),
          );
        }
      },
    );

    test('When an error frame has object details then they are decoded', () {
      final frame = codec.decode(
        jsonEncode({
          'type': 'error',
          'id': '1',
          'error': {
            'code': 'CONFLICT',
            'message': 'stale',
            'details': {'version': 2},
          },
        }),
      );

      expect((frame as RpcWebSocketErrorFrame).error.details, {'version': 2});
    });

    test(
      'When an error frame has non-object details then they decode as null',
      () {
        for (final details in <Object?>[
          null,
          'text',
          3,
          true,
          ['a'],
        ]) {
          final frame = codec.decode(
            jsonEncode({
              'type': 'error',
              'id': '1',
              'error': {
                'code': 'CONFLICT',
                'message': 'stale',
                'details': details,
              },
            }),
          );

          final error = (frame as RpcWebSocketErrorFrame).error;
          expect(error.details, isNull, reason: 'details: $details');
          expect(error.code, 'CONFLICT');
        }
      },
    );

    test('When extra fields are present then they are ignored', () {
      final decoded = codec.decode(
        jsonEncode({'type': 'cancel', 'id': '1', 'future-field': true}),
      );

      expect(decoded, isA<RpcWebSocketCancelFrame>());
    });

    for (final scenario in <(String, Object?)>[
      ('binary', <int>[1, 2]),
      ('invalid JSON', '{'),
      ('non-object JSON', '[]'),
      ('missing type', '{}'),
      ('non-string type', '{"type":1}'),
      ('empty id', '{"type":"cancel","id":""}'),
      ('non-string id', '{"type":"cancel","id":1}'),
      ('unknown type', '{"type":"unknown","id":"1"}'),
      ('missing call method', '{"type":"call","id":"1","kind":"unary"}'),
      (
        'empty call method',
        '{"type":"call","id":"1","kind":"unary","method":" "}',
      ),
      (
        'unknown call kind',
        '{"type":"call","id":"1","kind":"duplex","method":"x"}',
      ),
      ('non-object error', '{"type":"error","id":"1","error":"bad"}'),
      ('pull without count', '{"type":"pull","id":"1"}'),
      ('pull with zero count', '{"type":"pull","id":"1","count":0}'),
      ('pull with fractional count', '{"type":"pull","id":"1","count":1.5}'),
      ('end without id', '{"type":"end"}'),
      ('auth with a number', '{"type":"auth","bearerToken":1}'),
      ('auth with an empty token', '{"type":"auth","bearerToken":""}'),
      ('auth with a space', '{"type":"auth","bearerToken":"a b"}'),
      ('auth with a line break', r'{"type":"auth","bearerToken":"a\nb"}'),
      (
        'invalid error code',
        '{"type":"error","id":"1","error":{"code":"","message":"bad"}}',
      ),
      (
        'invalid error message',
        '{"type":"error","id":"1","error":{"code":"BAD_REQUEST","message":1}}',
      ),
    ]) {
      test('When ${scenario.$1} is decoded then it rejects the frame', () {
        expect(
          () => codec.decode(scenario.$2),
          throwsA(isA<RpcWebSocketProtocolException>()),
        );
      });
    }

    test('When an auth frame is decoded then it keeps its token', () {
      for (final token in ['a.b-c_d~e+f/g==', null]) {
        final decoded = codec.decode(
          codec.encode(RpcWebSocketAuthFrame(token)),
        );

        expect((decoded as RpcWebSocketAuthFrame).bearerToken, token);
      }
    });

    test('When a frame exceeds the limit then it is rejected', () {
      const limitedCodec = RpcWebSocketFrameCodec(maxFrameBytes: 32);

      expect(
        () => limitedCodec.decode('{"type":"cancel","id":"${'a' * 64}"}'),
        throwsA(isA<RpcWebSocketProtocolException>()),
      );
      expect(
        () => limitedCodec.encode(RpcWebSocketCancelFrame('é' * 32)),
        throwsA(isA<RpcWebSocketProtocolException>()),
      );
    });

    test('When a protocol exception is printed then it includes its type', () {
      const error = RpcWebSocketProtocolException('bad frame');

      expect(error.toString(), 'RpcWebSocketProtocolException: bad frame');
    });
  });
}
