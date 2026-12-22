import 'dart:io';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:test/test.dart';

void main() {
  group('Given static files', () {
    late Directory directory;

    setUp(() => directory = Directory.systemTemp.createTempSync('orpc_types'));
    tearDown(() => directory.deleteSync(recursive: true));

    for (final (name, type) in [
      ('app.js', 'application/javascript; charset=utf-8'),
      ('app.mjs', 'application/javascript; charset=utf-8'),
      ('app.wasm', 'application/wasm'),
      ('app.js.map', 'application/json; charset=utf-8'),
      ('app.webmanifest', 'application/manifest+json; charset=utf-8'),
      ('PHOTO.WEBP', 'image/webp'),
      ('font.woff2', 'font/woff2'),
      ('data.unknown', 'application/octet-stream'),
      ('LICENSE', 'application/octet-stream'),
    ]) {
      test('When $name is requested Then its type is $type', () async {
        File('${directory.path}/$name').writeAsStringSync('');
        final handler = createRpcHttpHandler(
          procedures: RpcProcedureRegistry(const []),
          staticAssets: RpcHttpStaticOptions(directory: directory.path),
        );

        final response = await handler(
          RpcHttpRequest(method: 'GET', path: '/$name'),
        );

        expect(response.statusCode, HttpStatus.ok);
        expect(response.headers['content-type'], type);
      });
    }
  });
}
