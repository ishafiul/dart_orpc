import 'dart:convert';
import 'dart:io';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:test/test.dart';

const _metadata = ProcedureMetadata(
  rpcMethod: 'user.echo',
  controllerNamespace: 'user',
  methodName: 'echo',
  outputTypeCode: 'Object?',
);

String _nested(int depth) => '${'[' * depth}${']' * depth}';

void main() {
  group('Given procedures that return their input', () {
    late RpcHttpHandler handler;
    late List<Object> reported;

    setUp(() {
      reported = [];
      handler = createRpcHttpHandler(
        procedures: RpcProcedureRegistry([
          RpcUnaryProcedure<Object?, Object?>(
            method: 'user.echo',
            metadata: _metadata,
            decodeInput: (rawInput) => rawInput,
            encodeOutput: (output) => output,
            handler: (_, input) => input,
          ),
        ]),
        restRoutes: RestRouteRegistry([
          RestUnaryRoute(
            method: 'POST',
            path: '/input',
            handler: (_, request, _) => decodeRestRpcInputBody(
              request,
              route: 'POST /input',
              parameterName: 'input',
            ),
          ),
          RestUnaryRoute(
            method: 'POST',
            path: '/body',
            handler: (_, request, _) => decodeRestBody<Object?>(
              rawBody: request.body,
              route: 'POST /body',
              parameterName: 'body',
              decode: (rawJson) => rawJson,
            ),
          ),
        ]),
      );
    });

    Future<RpcHttpResponse> post(
      String path,
      String body, {
      String contentType = 'application/json',
    }) async => handler(
      RpcHttpRequest(
        method: 'POST',
        path: path,
        body: body,
        headers: {'content-type': contentType},
        onError: (error, _) => reported.add(error),
      ),
    );

    for (final (path, wrap) in [
      ('/rpc', (String json) => '{"method":"user.echo","input":$json}'),
      ('/rpc/user.echo', (String json) => '{"a":$json}'),
      ('/input', (String json) => '{"a":$json}'),
      ('/body', (String json) => '{"a":$json}'),
    ]) {
      test('When JSON at the limit is posted to $path Then it is '
          'answered', () async {
        final response = await post(
          path,
          wrap(_nested(maxJsonNestingDepth - 1)),
        );

        expect(response.statusCode, HttpStatus.ok);
      });

      for (final depth in [maxJsonNestingDepth, 100000]) {
        test('When JSON with $depth levels too many is posted to $path Then '
            'it is a bad request', () async {
          final response = await post(path, wrap(_nested(depth)));

          expect(response.statusCode, HttpStatus.badRequest);
          final body = jsonDecode(response.body! as String) as JsonObject;
          expect(
            body['error'],
            allOf(
              containsPair('code', 'BAD_REQUEST'),
              containsPair('message', jsonNestedTooDeepMessage),
            ),
          );
          expect(reported, everyElement(isA<RpcException>()));
        });
      }
    }

    test('When a multipart document is too deep Then it is a bad '
        'request', () async {
      final json = '{"method":"user.echo","input":${_nested(100000)}}';
      final response = await post(
        '/rpc',
        '--b\r\ncontent-disposition: form-data; name="json"\r\n\r\n'
            '$json\r\n--b--\r\n',
        contentType: 'multipart/form-data; boundary=b',
      );

      expect(response.statusCode, HttpStatus.badRequest);
      expect('${response.body}', contains(jsonNestedTooDeepMessage));
    });
  });
}
