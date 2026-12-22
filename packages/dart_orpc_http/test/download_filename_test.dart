import 'dart:convert';
import 'dart:io';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:test/test.dart';

void main() {
  late File file;

  setUpAll(() async {
    final directory = await Directory.systemTemp.createTemp('orpc-download');
    addTearDown(() => directory.delete(recursive: true));
    file = await File('${directory.path}/data.txt').writeAsString('report');
  });

  Future<String?> disposition(String filename) async =>
      (await RpcHttpResponse.download(
        file,
        filename: filename,
      )).headers['content-disposition'];

  test('an ASCII name is sent as it is, with quotes escaped', () async {
    expect(
      await disposition(r'a "b" \c.txt'),
      r'attachment; filename="a \"b\" \\c.txt"',
    );
  });

  test('another name is sent as UTF-8 next to an ASCII fallback', () async {
    expect(
      await disposition("résumé (1)'s.pdf"),
      'attachment; filename="r_sum_ (1)\'s.pdf"; '
      "filename*=UTF-8''r%C3%A9sum%C3%A9%20%281%29%27s.pdf",
    );
    expect(
      await disposition('📄.txt'),
      'attachment; filename="_.txt"; '
      "filename*=UTF-8''%F0%9F%93%84.txt",
    );
  });

  test('a control character is refused', () {
    for (final name in ['a\r\nb', 'a\u0000b', 'a\u007fb']) {
      expect(
        () => RpcHttpResponse.download(file, filename: name),
        throwsArgumentError,
      );
    }
  });

  test('a server sends the file with a name outside ASCII', () async {
    final app = RpcHttpApp(
      procedures: RpcProcedureRegistry(const []),
      restRoutes: RestRouteRegistry([
        RestUnaryRoute(
          method: 'GET',
          path: '/download',
          handler: (_, _, _) =>
              RpcHttpResponse.download(file, filename: 'résumé.pdf'),
        ),
      ]),
    );
    final server = await app.listen(0, hostname: '127.0.0.1');
    addTearDown(() => server.close(force: true));
    final client = HttpClient();
    addTearDown(() => client.close(force: true));

    final request = await client.getUrl(
      Uri.parse('http://127.0.0.1:${server.port}/download'),
    );
    final response = await request.close();

    expect(response.statusCode, HttpStatus.ok);
    expect(await utf8.decodeStream(response), 'report');
  });
}
