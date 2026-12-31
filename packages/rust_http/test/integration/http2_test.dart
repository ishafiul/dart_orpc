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
        'HTTP/${request.protocolVersion} ${request.requestedUri.scheme} '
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

    expect(answer, ('2', 200, 'HTTP/2 http POST /path?q=1 h2c 5'));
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

    expect(answer, ('2', 200, 'HTTP/2 https GET /secure alpn 0'));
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

    expect(answer, ('1.1', 200, 'HTTP/1.1 https GET /old null 0'));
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

  test(
    'Given a server that streams request bodies When a client uploads over '
    'HTTP/2 Then the handler reads the start before the rest is sent',
    () async {
      if (!curlHttp2) return markTestSkipped('curl has no HTTP/2');
      final server = await RustHttpServer.bind(
        0,
        address: InternetAddress.loopbackIPv4,
        streamRequestBodies: true,
      );
      addTearDown(() => server.close(force: true));
      final started = Completer<void>();
      server.listen((request) async {
        final body = StringBuffer();
        await for (final chunk in utf8.decoder.bind(request)) {
          body.write(chunk);
          if (!started.isCompleted) started.complete();
        }
        request.response.write('got $body');
        await request.response.close();
      });

      final upload = await Process.start('curl', [
        '--silent',
        '--max-time',
        '10',
        '--http2-prior-knowledge',
        '--no-buffer',
        '--upload-file',
        '.',
        'http://127.0.0.1:${server.port}/upload',
      ]);
      addTearDown(upload.kill);
      final answer = utf8.decodeStream(upload.stdout);
      upload.stdin.write('first');
      await upload.stdin.flush();
      await started.future.timeout(const Duration(seconds: 5));
      upload.stdin.write(' last');
      await upload.stdin.close();

      expect(await answer, 'got first last');
    },
  );

  test('Given a streamed HTTP/2 upload over the limit When the handler reads '
      'it Then it gets the 413 as an error', () async {
    if (!curlHttp2) return markTestSkipped('curl has no HTTP/2');
    final server = await RustHttpServer.bind(
      0,
      address: InternetAddress.loopbackIPv4,
      streamRequestBodies: true,
      maxBodySize: 1000,
    );
    addTearDown(() => server.close(force: true));
    final started = Completer<void>();
    server.listen((request) async {
      try {
        await for (final _ in request) {
          if (!started.isCompleted) started.complete();
        }
        request.response.write('whole');
      } on RustHttpBodyException catch (error) {
        request.response
          ..statusCode = error.statusCode
          ..write('cut');
      }
      await request.response.close();
    });

    final upload = await Process.start('curl', [
      '--silent',
      '--max-time',
      '10',
      '--http2-prior-knowledge',
      '--upload-file',
      '.',
      '--write-out',
      ' %{http_code}',
      'http://127.0.0.1:${server.port}/upload',
    ]);
    addTearDown(upload.kill);
    final answer = utf8.decodeStream(upload.stdout);
    upload.stdin.write('small');
    await upload.stdin.flush();
    // More at once would get the 413 without the handler.
    await started.future.timeout(const Duration(seconds: 5));
    upload.stdin.write('x' * 5000);
    // curl may stop reading once it has the answer.
    unawaited(upload.stdin.close().catchError((Object _) {}));

    expect(await answer, 'cut 413');
  });

  group('WebSockets over HTTP/2', () {
    Future<Object?> connect(RustHttpServer server, String path) async {
      final run = await Process.run('node', [
        'test/integration/h2_websocket.mjs',
        '${server.port}',
        path,
      ]).timeout(const Duration(seconds: 20));
      expect(run.exitCode, 0, reason: '${run.stderr}');
      return jsonDecode('${run.stdout}');
    }

    var hasNode = false;
    late RustHttpServer server;
    final closeCodes = <int?>[];

    setUpAll(() async {
      try {
        hasNode = (await Process.run('node', ['--version'])).exitCode == 0;
      } on ProcessException {
        hasNode = false;
      }
    });

    setUp(() async {
      closeCodes.clear();
      server = await RustHttpServer.bind(
        0,
        address: InternetAddress.loopbackIPv4,
      );
      server.listen((request) async {
        if (request.uri.path != '/ws' ||
            !RustWebSocket.isUpgradeRequest(request)) {
          request.response.statusCode = 403;
          return request.response.close();
        }
        final socket = await RustWebSocket.upgrade(
          request,
          protocolSelector: (offered) => offered.first,
        );
        socket.listen(
          (message) => socket.add('echo $message'),
          onDone: () {
            closeCodes.add(socket.closeCode);
            unawaited(socket.close());
          },
        );
      });
    });

    tearDown(() => server.close(force: true));

    test('Given an upgrade handler When a client sends an extended CONNECT '
        'Then the same handler serves the socket', () async {
      if (!hasNode) return markTestSkipped('node is not installed');

      final result = await connect(server, '/ws');

      expect(result, {
        'status': 200,
        'protocol': 'chat',
        'text': 'echo hi',
        'close': 1000,
      });
      await pumpEventQueue();
      expect(closeCodes, [1000]);
    });

    test('Given a handler that refuses the upgrade When a client sends an '
        'extended CONNECT Then it gets the plain answer', () async {
      if (!hasNode) return markTestSkipped('node is not installed');

      expect(await connect(server, '/no'), {'status': 403, 'protocol': null});
    });
  });
}
