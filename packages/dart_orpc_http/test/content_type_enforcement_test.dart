import 'dart:convert';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:test/test.dart';

/// An `@RpcInput` body route: the input DTO is read from the body.
const _inputMetadata = ProcedureMetadata(
  rpcMethod: 'notes.create',
  controllerNamespace: 'notes',
  methodName: 'create',
  outputTypeCode: 'JsonObject',
  inputTypeCode: 'CreateNoteDto',
  path: RestProcedureMetadata(method: 'POST', path: '/notes'),
  parameters: [
    ProcedureParameterMetadata(
      parameterName: 'input',
      wireName: 'input',
      source: ProcedureParameterSourceKind.body,
      typeCode: 'CreateNoteDto',
    ),
  ],
);

/// An `@Body` route: no `@RpcInput`, so no input type.
ProcedureMetadata _bodyMetadata(String method) => ProcedureMetadata(
  rpcMethod: 'notes.${method.toLowerCase()}',
  controllerNamespace: 'notes',
  methodName: method.toLowerCase(),
  outputTypeCode: 'JsonObject',
  path: RestProcedureMetadata(method: method, path: '/notes/:id'),
  parameters: const [
    ProcedureParameterMetadata(
      parameterName: 'id',
      wireName: 'id',
      source: ProcedureParameterSourceKind.path,
      typeCode: 'String',
    ),
    ProcedureParameterMetadata(
      parameterName: 'note',
      wireName: 'note',
      source: ProcedureParameterSourceKind.body,
      typeCode: 'JsonObject?',
    ),
  ],
);

const _getMetadata = ProcedureMetadata(
  rpcMethod: 'notes.list',
  controllerNamespace: 'notes',
  methodName: 'list',
  outputTypeCode: 'JsonObject',
  path: RestProcedureMetadata(method: 'GET', path: '/notes'),
);

const _rpcMetadata = ProcedureMetadata(
  rpcMethod: 'notes.echo',
  controllerNamespace: 'notes',
  methodName: 'echo',
  outputTypeCode: 'JsonObject',
  inputTypeCode: 'JsonObject?',
);

void main() {
  late RpcHttpHandler handler;
  late List<String> calls;
  late List<Object> reported;

  RpcHttpResponse json(Object? value) => RpcHttpResponse(
    statusCode: 200,
    headers: const {'content-type': 'application/json'},
    body: jsonEncode(value),
  );

  setUp(() {
    calls = [];
    reported = [];
    handler = createRpcHttpHandler(
      procedures: RpcProcedureRegistry([
        RpcUnaryProcedure<Object?, JsonObject>(
          method: 'notes.echo',
          metadata: _rpcMetadata,
          decodeInput: (rawInput) => rawInput,
          encodeOutput: (output) => output,
          handler: (_, input) {
            calls.add('rpc');
            return {'input': input is Map ? 'object' : input};
          },
        ),
      ]),
      restRoutes: RestRouteRegistry([
        RestUnaryRoute(
          method: 'POST',
          path: '/notes',
          metadata: _inputMetadata,
          handler: (context, request, _) {
            calls.add('decode');
            final input = decodeRestRpcInputBody(
              request,
              route: 'POST /notes',
              parameterName: 'input',
            );
            calls.add('handler');
            return json({'keys': input.keys.toList()});
          },
        ),
        for (final method in ['POST', 'PUT', 'PATCH', 'DELETE'])
          RestUnaryRoute(
            method: method,
            path: '/notes/:id',
            metadata: _bodyMetadata(method),
            handler: (context, request, _) {
              calls.add('decode');
              final note = decodeRestBody<JsonObject?>(
                rawBody: request.body,
                route: '$method /notes/:id',
                parameterName: 'note',
                decode: (raw) => raw as JsonObject?,
              );
              calls.add('handler');
              return json({'note': note});
            },
          ),
        RestUnaryRoute(
          method: 'GET',
          path: '/notes',
          metadata: _getMetadata,
          handler: (context, request, _) {
            calls.add('handler');
            return json({'ok': true});
          },
        ),
        RpcHttpRoute.post('/raw', (context, request, _) {
          calls.add('handler');
          return RpcHttpResponse(statusCode: 200, body: request.body);
        }),
      ]),
    );
  });

  Future<(int, Object?)> send(
    String method,
    String path, {
    String? contentType,
    String body = '',
  }) async {
    final response = await handler(
      RpcHttpRequest(
        method: method,
        path: path,
        headers: {'content-type': ?contentType},
        bodyBytes: utf8.encode(body),
        onError: (error, _) => reported.add(error),
      ),
    );
    final text = response.body as String? ?? '';
    Object? decoded;
    try {
      decoded = text.isEmpty ? null : jsonDecode(text);
    } on FormatException {
      decoded = text;
    }
    return (response.statusCode, decoded);
  }

  void expectUnsupported(int status, Object? body) {
    expect(status, 415, reason: '$body');
    expect(((body! as Map)['error'] as Map)['code'], 'UNSUPPORTED_MEDIA_TYPE');
  }

  group('Given a REST POST route whose body is an @RpcInput DTO', () {
    const valid = '{"title":"Notes"}';

    test('When a valid JSON body is sent as text/plain then it is 415 and '
        'nothing runs', () async {
      final (status, body) = await send(
        'POST',
        '/notes',
        contentType: 'text/plain',
        body: valid,
      );

      expectUnsupported(status, body);
      expect(calls, isEmpty);
      expect(reported.single, isA<RpcException>());
      expect(
        ((body! as Map)['error'] as Map)['message'],
        'REST request bodies require an application/json or '
        'multipart/form-data content type.',
      );
    });

    test('When a body has no Content-Type then it is 415', () async {
      final (status, body) = await send('POST', '/notes', body: valid);

      expectUnsupported(status, body);
      expect(calls, isEmpty);
    });

    test('When the body is form-urlencoded then it is 415', () async {
      final (status, body) = await send(
        'POST',
        '/notes',
        contentType: 'application/x-www-form-urlencoded',
        body: 'title=Notes',
      );

      expectUnsupported(status, body);
      expect(calls, isEmpty);
    });

    for (final type in [
      'application/json; charset=utf-8',
      'Application/JSON',
      'application/merge-patch+json',
    ]) {
      test('When the body is sent as "$type" then it succeeds', () async {
        final (status, body) = await send(
          'POST',
          '/notes',
          contentType: type,
          body: valid,
        );

        expect(status, 200, reason: '$body');
        expect(body, {
          'keys': ['title'],
        });
      });
    }

    test(
      'When there is no body and no Content-Type then it decodes as today',
      () async {
        final (status, body) = await send('POST', '/notes');

        expect(status, 200, reason: '$body');
        expect(body, {'keys': <Object?>[]});
      },
    );

    test(
      'When the body is whitespace only with no Content-Type then it is 415',
      () async {
        final (status, body) = await send('POST', '/notes', body: '  \n');

        expectUnsupported(status, body);
        expect(calls, isEmpty);
      },
    );

    test(
      'When an empty body has an unacceptable Content-Type then it is 415',
      () async {
        final (status, body) = await send(
          'POST',
          '/notes',
          contentType: 'text/plain',
        );

        expectUnsupported(status, body);
      },
    );

    test('When the body is multipart then it is accepted', () async {
      final encoded = _multipart();
      final response = await handler(
        RpcHttpRequest(
          method: 'POST',
          path: '/notes',
          headers: {'content-type': encoded.contentType},
          bodyBytes: encoded.body,
        ),
      );

      expect(response.statusCode, 200, reason: '${response.body}');
      expect(calls, ['decode', 'handler']);
    });
  });

  group('Given REST routes with an @Body parameter', () {
    for (final method in ['POST', 'PUT', 'PATCH', 'DELETE']) {
      test(
        'When a $method body is sent as text/plain then it is 415',
        () async {
          final (status, body) = await send(
            method,
            '/notes/1',
            contentType: 'text/plain',
            body: '{"title":"Notes"}',
          );

          expectUnsupported(status, body);
          expect(calls, isEmpty);
          expect(
            ((body! as Map)['error'] as Map)['message'],
            'REST request bodies require an application/json content type.',
          );
        },
      );

      test('When a $method body has no Content-Type then it is 415', () async {
        final (status, body) = await send(
          method,
          '/notes/1',
          body: '{"title":"Notes"}',
        );

        expectUnsupported(status, body);
        expect(calls, isEmpty);
      });

      test('When a $method body is JSON then it succeeds', () async {
        final (status, body) = await send(
          method,
          '/notes/1',
          contentType: 'application/json',
          body: '{"title":"Notes"}',
        );

        expect(status, 200, reason: '$body');
        expect(body, {
          'note': {'title': 'Notes'},
        });
      });
    }

    test(
      'When the optional body is absent with no Content-Type then it decodes '
      'as no input',
      () async {
        final (status, body) = await send('PATCH', '/notes/1');

        expect(status, 200, reason: '$body');
        expect(body, {'note': null});
      },
    );

    test('When the body is multipart then it is 415', () async {
      final encoded = _multipart();
      final response = await handler(
        RpcHttpRequest(
          method: 'POST',
          path: '/notes/1',
          headers: {'content-type': encoded.contentType},
          bodyBytes: encoded.body,
        ),
      );

      expect(response.statusCode, 415);
      expect(calls, isEmpty);
    });
  });

  group('Given a REST route with no body', () {
    for (final type in [null, 'text/plain', 'application/xml', '']) {
      test('When a GET arrives with Content-Type $type then it is '
          'unchanged', () async {
        final (status, body) = await send(
          'GET',
          '/notes',
          contentType: type,
          body: type == null ? '' : 'ignored',
        );

        expect(status, 200, reason: '$body');
        expect(calls, ['handler']);
      });
    }
  });

  group('Given a hand-written RpcHttpRoute', () {
    test('When it receives a text/plain body then it is untouched', () async {
      final (status, body) = await send(
        'POST',
        '/raw',
        contentType: 'text/plain',
        body: 'hello',
      );

      expect(status, 200);
      expect(body, 'hello');
    });
  });

  group('Given POST /rpc and POST /rpc/{method}', () {
    for (final body in ['{"method":"notes.echo","input":null}', ' ']) {
      test('When /rpc gets the body ${jsonEncode(body)} with no Content-Type '
          'then it is 415', () async {
        final (status, response) = await send('POST', '/rpc', body: body);

        expectUnsupported(status, response);
        expect(
          ((response! as Map)['error'] as Map)['message'],
          'RPC requests require a JSON or multipart/form-data content type.',
        );
        expect(calls, isEmpty);
      });
    }

    for (final body in ['{"a":1}', ' ']) {
      test('When /rpc/{method} gets the body ${jsonEncode(body)} with no '
          'Content-Type then it is 415', () async {
        final (status, response) = await send(
          'POST',
          '/rpc/notes.echo',
          body: body,
        );

        expectUnsupported(status, response);
        expect(calls, isEmpty);
      });
    }

    test('When /rpc/{method} gets no body and no Content-Type then it runs '
        'with no input', () async {
      final (status, body) = await send('POST', '/rpc/notes.echo');

      expect(status, 200, reason: '$body');
      expect(body, {
        'data': {'input': null},
      });
    });

    test('When /rpc gets JSON then it works as before', () async {
      final (status, body) = await send(
        'POST',
        '/rpc',
        contentType: 'application/json; charset=utf-8',
        body: '{"method":"notes.echo","input":{"a":1}}',
      );

      expect(status, 200, reason: '$body');
      expect(body, {
        'data': {'input': 'object'},
      });
    });

    test('When /rpc gets text/plain then it is 415 as before', () async {
      final (status, body) = await send(
        'POST',
        '/rpc/notes.echo',
        contentType: 'text/plain',
        body: '{"a":1}',
      );

      expectUnsupported(status, body);
    });
  });
}

({String contentType, List<int> body}) _multipart() {
  final extracted = extractRpcFiles({
    'title': 'Notes',
    'file': RpcFile(filename: 'a.txt', bytes: utf8.encode('a')),
  });
  final encoded = RpcMultipart.encode(extracted.json, extracted.files!);
  return (contentType: encoded.contentType, body: encoded.body);
}
