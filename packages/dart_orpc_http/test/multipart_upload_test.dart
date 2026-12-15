import 'dart:convert';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:test/test.dart';

const _metadata = ProcedureMetadata(
  rpcMethod: 'files.describe',
  controllerNamespace: 'files',
  methodName: 'describe',
  outputTypeCode: 'JsonObject',
);

JsonObject _describe(Object? input) {
  final json = input! as Map<String, Object?>;
  final file = json['file']! as RpcFile;
  return {
    'title': json['title'],
    'filename': file.filename,
    'contentType': file.contentType,
    'text': utf8.decode(file.bytes),
  };
}

void main() {
  late RpcHttpHandler handler;
  late List<Object> reported;
  final file = RpcFile(
    filename: 'notes.txt',
    bytes: utf8.encode('hello'),
    contentType: 'text/plain',
  );
  const described = {
    'title': 'Notes',
    'filename': 'notes.txt',
    'contentType': 'text/plain',
    'text': 'hello',
  };

  setUp(() {
    reported = [];
    handler = createRpcHttpHandler(
      procedures: RpcProcedureRegistry([
        RpcUnaryProcedure<Object?, JsonObject>(
          method: 'files.describe',
          metadata: _metadata,
          decodeInput: (rawInput) => rawInput,
          encodeOutput: (output) => output,
          handler: (_, input) => _describe(input),
        ),
      ]),
      restRoutes: RestRouteRegistry([
        RestUnaryRoute(
          method: 'POST',
          path: '/files',
          metadata: _metadata,
          handler: (context, request, _) => RpcHttpResponse(
            statusCode: 200,
            headers: const {'content-type': 'application/json'},
            body: jsonEncode(
              _describe(
                decodeRestRpcInputBody(
                  request,
                  route: 'POST /files',
                  parameterName: 'input',
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  });

  Future<(int, Object?)> post(String path, Object? json) async {
    final extracted = extractRpcFiles(json);
    final encoded = RpcMultipart.encode(extracted.json, extracted.files!);
    final response = await handler(
      RpcHttpRequest(
        method: 'POST',
        path: path,
        bodyBytes: encoded.body,
        headers: {'content-type': encoded.contentType},
        onError: (error, _) => reported.add(error),
      ),
    );
    return (response.statusCode, jsonDecode(response.body as String));
  }

  group('Given a procedure that takes a file', () {
    test(
      'When POST /rpc sends a multipart envelope then the input holds the file',
      () async {
        final (status, body) = await post('/rpc', {
          'method': 'files.describe',
          'input': {'title': 'Notes', 'file': file},
        });

        expect(status, 200, reason: '$body');
        expect(body, {'data': described});
      },
    );

    test('When POST /rpc/{method} sends a multipart input then the input holds the file', () async {
      final (status, body) = await post('/rpc/files.describe', {
        'title': 'Notes',
        'file': file,
      });

      expect(status, 200, reason: '$body');
      expect(body, {'data': described});
    });

    test('When a REST route receives a multipart body then the input holds the file', () async {
      final (status, body) = await post('/files', {
        'title': 'Notes',
        'file': file,
      });

      expect(status, 200, reason: '$body');
      expect(body, described);
    });

    test(
      'When the multipart body is malformed then it is a reported BAD_REQUEST',
      () async {
        final response = await handler(
          RpcHttpRequest(
            method: 'POST',
            path: '/rpc/files.describe',
            body: 'not multipart',
            headers: const {'content-type': 'multipart/form-data; boundary=x'},
            onError: (error, _) => reported.add(error),
          ),
        );

        expect(response.statusCode, 400);
        expect(
          response.body as String,
          contains('Multipart request body is invalid'),
        );
        expect(reported.single, isA<RpcException>());
      },
    );

    test(
      'When the body has another media type then it is UNSUPPORTED_MEDIA_TYPE',
      () async {
        final response = await handler(
          const RpcHttpRequest(
            method: 'POST',
            path: '/rpc/files.describe',
            body: 'x',
            headers: {'content-type': 'text/plain'},
          ),
        );

        expect(response.statusCode, 415);
        expect(response.body as String, contains('multipart/form-data'));
      },
    );
  });
}
