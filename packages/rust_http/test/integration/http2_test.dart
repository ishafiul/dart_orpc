// HTTP/2 from Dart's side: the same handlers, reached by curl over
// prior-knowledge h2c and over TLS with ALPN. dart:io has no HTTP/2
// client, so these run where curl supports HTTP/2.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:rust_http/rust_http.dart';
import 'package:test/test.dart';

void main() {
  late Directory directory;
  late String certificatePath;
  late RustHttpTls tls;
  var curlHttp2 = false;

  setUpAll(() async {
    final version = await Process.run('curl', ['-V']);
    curlHttp2 = version.exitCode == 0 && '${version.stdout}'.contains('HTTP2');
    directory = await Directory.systemTemp.createTemp('rust_http_h2_');
    final key = '${directory.path}/key.pem';
    certificatePath = '${directory.path}/cert.pem';
    final made = await Process.run('openssl', [
      'req',
      '-x509',
      '-newkey',
      'ec',
      '-pkeyopt',
      'ec_paramgen_curve:prime256v1',
      '-nodes',
      '-keyout',
      key,
      '-out',
      certificatePath,
      '-days',
      '1',
      '-subj',
      '/CN=localhost',
      '-addext',
      'subjectAltName=DNS:localhost,IP:127.0.0.1',
      '-addext',
      'extendedKeyUsage=serverAuth',
      '-addext',
      'keyUsage=digitalSignature',
    ]);
    if (made.exitCode != 0) fail('openssl failed: ${made.stderr}');
    tls = await RustHttpTls.fromFiles(
      certificateChain: certificatePath,
      privateKey: key,
    );
  });

  tearDownAll(() => directory.delete(recursive: true));

  void handle(HttpRequest request) async {
    final body = await utf8.decodeStream(request);
    request.response
      ..headers.contentType = ContentType.text
      ..write(
        '${request.method} ${request.uri} '
        '${request.headers.value('x-name')} ${body.length}',
      );
    await request.response.close();
  }

  /// Runs curl; returns the HTTP version, the status and the body.
  Future<(String, int, String)> curl(List<String> args) async {
    final result = await Process.run('curl', [
      '--silent',
      '--show-error',
      '--max-time',
      '10',
      '--write-out',
      '\n%{http_version} %{http_code}',
      ...args,
    ]);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    final output = '${result.stdout}';
    final split = output.lastIndexOf('\n');
    final parts = output.substring(split + 1).split(' ');
    return (parts[0], int.parse(parts[1]), output.substring(0, split));
  }

  test('Given a plain server When curl speaks h2c with prior knowledge Then '
      'the handler answers over HTTP/2', () async {
    if (!curlHttp2) return markTestSkipped('curl has no HTTP/2');
    final server = await RustHttpServer.bind(
      0,
      address: InternetAddress.loopbackIPv4,
    );
    addTearDown(() => server.close(force: true));
    server.listen(handle);

    final answer = await curl([
      '--http2-prior-knowledge',
      '-H',
      'x-name: h2c',
      '--data',
      'hello',
      'http://127.0.0.1:${server.port}/path?q=1',
    ]);

    expect(answer, ('2', 200, 'POST /path?q=1 h2c 5'));
  });

  test('Given a TLS server When curl offers h2 through ALPN Then the handler '
      'answers over HTTP/2', () async {
    if (!curlHttp2) return markTestSkipped('curl has no HTTP/2');
    final server = await RustHttpServer.bindSecure(
      0,
      address: InternetAddress.loopbackIPv4,
      tls: tls,
    );
    addTearDown(() => server.close(force: true));
    server.listen(handle);

    final answer = await curl([
      '--http2',
      '--cacert',
      certificatePath,
      '-H',
      'x-name: alpn',
      'https://localhost:${server.port}/secure',
    ]);

    expect(answer, ('2', 200, 'GET /secure alpn 0'));
  });

  test('Given a TLS server When curl only speaks HTTP/1.1 Then it is still '
      'served', () async {
    if (!curlHttp2) return markTestSkipped('curl has no HTTP/2');
    final server = await RustHttpServer.bindSecure(
      0,
      address: InternetAddress.loopbackIPv4,
      tls: tls,
    );
    addTearDown(() => server.close(force: true));
    server.listen(handle);

    final answer = await curl([
      '--http1.1',
      '--cacert',
      certificatePath,
      'https://localhost:${server.port}/old',
    ]);

    expect(answer, ('1.1', 200, 'GET /old null 0'));
  });

  test('Given a streamed answer with nothing to send When the HTTP/2 client '
      'leaves Then done fails', () async {
    if (!curlHttp2) return markTestSkipped('curl has no HTTP/2');
    final server = await RustHttpServer.bind(0, address: 'localhost');
    addTearDown(() => server.close(force: true));
    final source = StreamController<List<int>>();
    addTearDown(source.close);
    final left = Completer<Object>();
    server.listen((request) {
      request.response.bufferOutput = false;
      unawaited(request.response.done.then((_) {}, onError: left.complete));
      unawaited(request.response.addStream(source.stream));
      source.add([97]);
    });

    final result = await Process.run('curl', [
      '--silent',
      '--http2-prior-knowledge',
      '--max-time',
      '1',
      'http://localhost:${server.port}/events',
    ]);

    expect(result.stdout, 'a');
    expect(
      await left.future.timeout(const Duration(seconds: 5)),
      isA<HttpException>(),
    );
  });
}
