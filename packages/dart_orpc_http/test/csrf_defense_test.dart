import 'dart:convert';
import 'dart:io';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:test/test.dart';

const _evil = 'https://evil.example';
const _app = 'https://app.example';

const _echoMetadata = ProcedureMetadata(
  rpcMethod: 'notes.echo',
  controllerNamespace: 'notes',
  methodName: 'echo',
  outputTypeCode: 'JsonObject',
  inputTypeCode: 'JsonObject?',
);

const _createMetadata = ProcedureMetadata(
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

final class _Harness {
  _Harness(this.server, this.calls, this.errors, this.completions);

  final RpcHttpServer server;
  final List<String> calls;
  final List<RpcHttpErrorEvent> errors;
  final List<RpcHttpCompletion> completions;

  Uri uri(String path) =>
      Uri.parse('http://${server.address.address}:${server.port}$path');

  Future<void> close() => server.close(force: true);
}

Future<_Harness> _start({RpcHttpCsrfOptions? csrf, CorsOptions? cors}) async {
  final calls = <String>[];
  final errors = <RpcHttpErrorEvent>[];
  final completions = <RpcHttpCompletion>[];
  final app = RpcHttpApp(
    procedures: RpcProcedureRegistry([
      RpcUnaryProcedure<Object?, JsonObject>(
        method: 'notes.echo',
        metadata: _echoMetadata,
        decodeInput: (rawInput) {
          calls.add('decode');
          return rawInput;
        },
        encodeOutput: (output) => output,
        handler: (_, input) {
          calls.add('rpc');
          return {'ok': true};
        },
      ),
    ]),
    restRoutes: RestRouteRegistry([
      RestUnaryRoute(
        method: 'POST',
        path: '/notes',
        metadata: _createMetadata,
        handler: (context, request, _) {
          calls.add('decode');
          decodeRestRpcInputBody(
            request,
            route: 'POST /notes',
            parameterName: 'input',
          );
          calls.add('rest');
          return {'ok': true};
        },
      ),
    ]),
    serverOptions: RpcHttpServerOptions(
      csrf: csrf,
      cors: cors,
      onError: errors.add,
      onComplete: completions.add,
    ),
    upgradeHandlers: [_FakeUpgradeHandler(calls)],
  );
  final server = await app.listen(
    0,
    hostname: InternetAddress.loopbackIPv4.address,
  );
  return _Harness(server, calls, errors, completions);
}

final class _Response {
  const _Response(this.statusCode, this.headers, this.body);

  final int statusCode;
  final HttpHeaders headers;
  final String body;

  String? get code {
    try {
      return ((jsonDecode(body) as Map)['error'] as Map?)?['code'] as String?;
    } on FormatException {
      return null;
    }
  }
}

Future<_Response> _send(
  Uri uri, {
  String method = 'POST',
  Map<String, String> headers = const {},
  List<int> body = const [],
}) async {
  final client = HttpClient();
  try {
    final request = await client.openUrl(method, uri);
    headers.forEach(request.headers.set);
    if (body.isNotEmpty) {
      request.contentLength = body.length;
      request.add(body);
    }
    final response = await request.close();
    return _Response(
      response.statusCode,
      response.headers,
      await utf8.decoder.bind(response).join(),
    );
  } finally {
    client.close(force: true);
  }
}

({String contentType, List<int> body}) _multipart(JsonObject json) {
  final extracted = extractRpcFiles({
    ...json,
    'file': RpcFile(filename: 'a.txt', bytes: utf8.encode('a')),
  });
  final encoded = RpcMultipart.encode(extracted.json, extracted.files!);
  return (contentType: encoded.contentType, body: encoded.body);
}

Future<_Response> _postMultipart(
  _Harness harness,
  String path, {
  Map<String, String> headers = const {},
}) {
  final payload = path == '/rpc'
      ? _multipart({'method': 'notes.echo', 'input': <String, Object?>{}})
      : _multipart({'title': 'Notes'});
  return _send(
    harness.uri(path),
    headers: {'content-type': payload.contentType, ...headers},
    body: payload.body,
  );
}

void main() {
  const paths = ['/rpc', '/rpc/notes.echo', '/notes'];

  group('Given default server options', () {
    late _Harness harness;
    setUp(() async => harness = await _start());
    tearDown(() => harness.close());

    for (final path in paths) {
      test('When a cross-site multipart request reaches $path then it is a 403 '
          'and nothing is decoded', () async {
        final response = await _postMultipart(
          harness,
          path,
          headers: {'sec-fetch-site': 'cross-site', 'origin': _evil},
        );

        expect(response.statusCode, 403, reason: response.body);
        expect(response.code, 'FORBIDDEN');
        expect(harness.calls, isEmpty);
      });

      test(
        'When a multipart request to $path has only a foreign Origin then it '
        'is a 403',
        () async {
          final response = await _postMultipart(
            harness,
            path,
            headers: {'origin': _evil},
          );

          expect(response.statusCode, 403, reason: response.body);
        },
      );

      test('When a same-origin multipart request reaches $path then it is '
          'accepted', () async {
        final response = await _postMultipart(
          harness,
          path,
          headers: {'sec-fetch-site': 'same-origin', 'origin': _evil},
        );

        expect(response.statusCode, 200, reason: response.body);
      });

      test('When a multipart request to $path has no browser headers then it '
          'is accepted', () async {
        final response = await _postMultipart(harness, path);

        expect(response.statusCode, 200, reason: response.body);
      });
    }

    test(
      'When the Origin matches the Host then a multipart request is accepted',
      () async {
        final self = harness.uri('').origin;
        final response = await _postMultipart(
          harness,
          '/notes',
          headers: {'origin': self},
        );

        expect(response.statusCode, 200, reason: response.body);
      },
    );

    test(
      'When a cross-site request sends JSON then it is not checked',
      () async {
        final response = await _send(
          harness.uri('/rpc/notes.echo'),
          headers: {
            'content-type': 'application/json',
            'sec-fetch-site': 'cross-site',
            'origin': _evil,
          },
          body: utf8.encode('{}'),
        );

        expect(response.statusCode, 200, reason: response.body);
      },
    );

    test(
      'When a request is rejected then it takes the shared error path',
      () async {
        final response = await _postMultipart(
          harness,
          '/rpc',
          headers: {'sec-fetch-site': 'same-site', 'origin': _evil},
        );

        expect(response.statusCode, 403);
        expect(response.headers.value('x-request-id'), isNotEmpty);
        expect(response.body, isNot(contains('evil')));
        final message =
            ((jsonDecode(response.body) as Map)['error'] as Map)['message'];
        expect(message, contains('cross-site'));
        expect(harness.errors, hasLength(1));
        expect(
          (harness.errors.single.error as RpcException).code,
          RpcErrorCode.forbidden,
        );
        await _until(() => harness.completions.isNotEmpty);
        expect(harness.completions.single.statusCode, 403);
      },
    );

    test('When a cross-site WebSocket upgrade arrives then it gets 403 before '
        'the upgrade handler runs', () async {
      final response = await _send(
        harness.uri('/ws'),
        method: 'GET',
        headers: {
          'connection': 'Upgrade',
          'upgrade': 'websocket',
          'sec-fetch-site': 'cross-site',
          'origin': _evil,
        },
      );

      expect(response.statusCode, 403);
      expect(harness.calls, isEmpty);
    });

    test(
      'When a same-origin WebSocket upgrade arrives then it upgrades',
      () async {
        final response = await _send(
          harness.uri('/ws'),
          method: 'GET',
          headers: {
            'connection': 'Upgrade',
            'upgrade': 'websocket',
            'sec-fetch-site': 'same-origin',
            'origin': harness.uri('/').origin,
          },
        );

        expect(response.statusCode, 200);
        expect(harness.calls, ['upgrade']);
      },
    );

    test('When a cross-site multipart request reaches an upgrade handler then '
        'it gets 403', () async {
      final payload = _multipart({'title': 'Notes'});
      final response = await _send(
        harness.uri('/ws'),
        headers: {
          'content-type': payload.contentType,
          'sec-fetch-site': 'cross-site',
          'origin': _evil,
        },
        body: payload.body,
      );

      expect(response.statusCode, 403);
      expect(harness.calls, isEmpty);
    });
  });

  group('Given CORS options configured', () {
    test('When CORS allows the origin exactly then a cross-site multipart '
        'request is accepted', () async {
      for (final cors in [
        const CorsOptions(allowOrigin: _app),
        const CorsOptions(allowedOrigins: [_app]),
        CorsOptions(allowOriginPredicate: (origin) => origin == _app),
      ]) {
        final harness = await _start(cors: cors);
        try {
          final response = await _postMultipart(
            harness,
            '/notes',
            headers: {'sec-fetch-site': 'cross-site', 'origin': _app},
          );
          expect(response.statusCode, 200, reason: response.body);
        } finally {
          await harness.close();
        }
      }
    });

    test('When the CSRF options trust the origin then a cross-site multipart '
        'request is accepted', () async {
      final harness = await _start(
        csrf: const RpcHttpCsrfOptions(trustedOrigins: [_app]),
      );
      try {
        final response = await _postMultipart(
          harness,
          '/rpc',
          headers: {'sec-fetch-site': 'cross-site', 'origin': _app},
        );
        expect(response.statusCode, 200, reason: response.body);
      } finally {
        await harness.close();
      }
    });

    test('When CORS allows "*" then a cross-site multipart request is a 403 '
        'with CORS headers', () async {
      final harness = await _start(cors: const CorsOptions());
      try {
        final response = await _postMultipart(
          harness,
          '/notes',
          headers: {'sec-fetch-site': 'cross-site', 'origin': _app},
        );
        expect(response.statusCode, 403, reason: response.body);
        expect(response.headers.value('access-control-allow-origin'), '*');
      } finally {
        await harness.close();
      }
    });
  });

  group('Given protectAllUnsafeMethods', () {
    late _Harness harness;
    setUp(
      () async => harness = await _start(
        csrf: const RpcHttpCsrfOptions(protectAllUnsafeMethods: true),
      ),
    );
    tearDown(() => harness.close());

    for (final (path, contentType) in [
      ('/rpc/notes.echo', 'application/json'),
      ('/notes', 'application/json'),
      ('/rpc/notes.echo', 'text/plain'),
    ]) {
      test(
        'When a cross-site $contentType POST reaches $path then it is a 403',
        () async {
          final response = await _send(
            harness.uri(path),
            headers: {
              'content-type': contentType,
              'sec-fetch-site': 'cross-site',
              'origin': _evil,
            },
            body: utf8.encode('{}'),
          );

          expect(response.statusCode, 403, reason: response.body);
          expect(response.code, 'FORBIDDEN');
          expect(harness.calls, isEmpty);
        },
      );
    }

    test('When a cross-site text/plain POST to a REST body route fails both '
        'checks then the CSRF 403 wins', () async {
      final response = await _send(
        harness.uri('/notes'),
        headers: {
          'content-type': 'text/plain',
          'sec-fetch-site': 'cross-site',
          'origin': _evil,
        },
        body: utf8.encode('{"title":"Notes"}'),
      );

      expect(response.statusCode, 403, reason: response.body);
      expect(response.code, 'FORBIDDEN');
    });

    test(
      'When same-origin and non-browser JSON requests arrive then they pass',
      () async {
        for (final headers in [
          {'sec-fetch-site': 'same-origin'},
          <String, String>{},
        ]) {
          final response = await _send(
            harness.uri('/rpc/notes.echo'),
            headers: {'content-type': 'application/json', ...headers},
            body: utf8.encode('{}'),
          );
          expect(response.statusCode, 200, reason: response.body);
        }
      },
    );

    test('When a cross-site GET arrives then it is not checked', () async {
      final response = await _send(
        harness.uri('/notes'),
        method: 'GET',
        headers: {'sec-fetch-site': 'cross-site', 'origin': _evil},
      );

      expect(response.statusCode, 405, reason: response.body);
    });
  });

  group('Given the CSRF check turned off', () {
    late _Harness harness;
    setUp(
      () async => harness = await _start(csrf: RpcHttpCsrfOptions.disabled),
    );
    tearDown(() => harness.close());

    test(
      'When a cross-site multipart request arrives then it is accepted',
      () async {
        final response = await _postMultipart(
          harness,
          '/notes',
          headers: {'sec-fetch-site': 'cross-site', 'origin': _evil},
        );

        expect(response.statusCode, 200, reason: response.body);
      },
    );

    test('When a cross-site text/plain body arrives then the Content-Type rule '
        'still applies', () async {
      final response = await _send(
        harness.uri('/notes'),
        headers: {
          'content-type': 'text/plain',
          'sec-fetch-site': 'cross-site',
          'origin': _evil,
        },
        body: utf8.encode('{"title":"Notes"}'),
      );

      expect(response.statusCode, 415, reason: response.body);
    });
  });
}

Future<void> _until(bool Function() condition) async {
  for (var i = 0; i < 100 && !condition(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

final class _FakeUpgradeHandler implements RpcHttpUpgradeHandler {
  _FakeUpgradeHandler(this.calls);

  final List<String> calls;

  @override
  bool canHandle(HttpRequest request) => request.uri.path == '/ws';

  @override
  Future<void> handle(
    HttpRequest request,
    RpcContext context,
    RpcUpgradeErrorReporter reportError,
  ) async {
    calls.add('upgrade');
    request.response.statusCode = HttpStatus.ok;
    await request.response.close();
  }

  @override
  Future<void> close({required Duration gracePeriod}) async {}
}
