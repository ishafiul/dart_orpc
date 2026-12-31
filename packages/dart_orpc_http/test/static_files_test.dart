import 'dart:convert';
import 'dart:io';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:test/test.dart';

void main() {
  late Directory root;
  late RpcHttpHandler handler;

  void write(String path, String text) => File('${root.path}/$path')
    ..createSync(recursive: true)
    ..writeAsStringSync(text);

  RpcHttpHandler serve(RpcHttpStaticOptions options) => createRpcHttpHandler(
    procedures: RpcProcedureRegistry(const []),
    staticAssets: options,
  );

  setUp(() {
    final parent = Directory.systemTemp.createTempSync('orpc_static');
    addTearDown(() => parent.deleteSync(recursive: true));
    File('${parent.path}/outside.txt').writeAsStringSync('outside');
    root = Directory('${parent.path}/www')..createSync();
    write('index.html', 'home');
    write('docs/index.html', 'docs');
    write('.env', 'KEY=secret');
    write('.git/config', 'git');
    write('docs/.secret/key.txt', 'key');
    write('.well-known/security.txt', 'contact');
    write('a b/ü.txt', 'spaces');
    handler = serve(
      RpcHttpStaticOptions(path: '/static', directory: root.path),
    );
  });

  Future<RpcHttpResponse> get(String path) async =>
      await handler(RpcHttpRequest(method: 'GET', path: path));

  Future<String> textOf(RpcHttpResponse response) async =>
      switch (response.content) {
        RpcStreamingHttpBody(:final chunks) => utf8.decodeStream(chunks),
        RpcBufferedHttpBody(:final value) => '$value',
      };

  group('Given a static directory', () {
    for (final (path, text) in [
      ('/static/', 'home'),
      ('/static/index.html', 'home'),
      ('/static/docs/', 'docs'),
      ('/static//docs/', 'docs'),
      ('/static/.well-known/security.txt', 'contact'),
      ('/static/a%20b/%C3%BC.txt', 'spaces'),
    ]) {
      test('When $path is requested Then its file is served', () async {
        final response = await get(path);

        expect(response.statusCode, HttpStatus.ok);
        expect(await textOf(response), text);
      });
    }

    for (final path in [
      '/static/foo:bar',
      '/static/file:/etc/hosts',
      '/static///host/share',
      '/static/a%2Fb',
      '/static/docs%2Findex.html',
      '/static/..%2foutside.txt',
      '/static/../outside.txt',
      '/static/%2e%2e/outside.txt',
      '/static/%00',
      '/static/%ff',
      '/static/%zz',
      '/static/missing',
      '/static/.env',
      '/static/.git/config',
      '/static/%2eenv',
      '/static/docs/.secret/key.txt',
    ]) {
      test('When $path is requested Then it is not found', () async {
        final response = await get(path);

        expect(response.statusCode, HttpStatus.notFound);
      });
    }
  });

  group('Given a directory without a slash at the end', () {
    for (final (uri, location) in [
      ('/static', './static/'),
      ('/static/docs', './docs/'),
      ('/static/docs?a=1&b=%20x', './docs/?a=1&b=%20x'),
      ('/static//docs', './docs/'),
      ('/static/a%20dir', './a%20dir/'),
    ]) {
      for (final method in ['GET', 'HEAD']) {
        test('When $method $uri is requested Then it redirects to '
            '$location', () async {
          write('a dir/index.html', 'spaces');
          final parsed = Uri.parse(uri);

          final response = await handler(
            RpcHttpRequest(method: method, path: parsed.path, uri: parsed),
          );

          expect(response.statusCode, HttpStatus.movedPermanently);
          expect(response.headers['location'], location);
          expect(parsed.resolve(location).path, '${parsed.path}/');
        });
      }
    }

    test('When it has no default document Then it is not found', () async {
      Directory('${root.path}/empty').createSync();

      final response = await get('/static/empty');

      expect(response.statusCode, HttpStatus.notFound);
    });

    test('When middleware rewrote the path to it Then its page is '
        'served', () async {
      final response = await handler(
        RpcHttpRequest(
          method: 'GET',
          path: '/static/',
          uri: Uri.parse('/settings'),
        ),
      );

      expect(response.statusCode, HttpStatus.ok);
      expect(await textOf(response), 'home');
    });
  });

  test('Given serveDotfiles When a dotfile is requested Then it is '
      'served', () async {
    handler = serve(
      RpcHttpStaticOptions(
        path: '/static',
        directory: root.path,
        serveDotfiles: true,
      ),
    );

    final response = await get('/static/.env');

    expect(response.statusCode, HttpStatus.ok);
    expect(await textOf(response), 'KEY=secret');
  });
}
