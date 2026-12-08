// RpcHttpApp.listen(tls:) and RpcHttpIsolateServer.start(tls:): the app
// served over HTTPS. The certificate is made with the openssl tool at test
// time, so no private key is checked in.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:test/test.dart';

const _metadata = ProcedureMetadata(
  rpcMethod: 'greet.hello',
  controllerNamespace: 'greet',
  methodName: 'hello',
  outputTypeCode: 'JsonObject',
);

RpcHttpApp _app({RpcObserver? observer}) => RpcHttpApp(
  procedures: RpcProcedureRegistry([
    RpcUnaryProcedure<Null, JsonObject>(
      method: 'greet.hello',
      metadata: _metadata,
      decodeInput: (_) => null,
      encodeOutput: (output) => output,
      handler: (_, _) => {'hello': 'tls'},
    ),
  ]),
  restRoutes: RestRouteRegistry([
    RestUnaryRoute(
      method: 'GET',
      path: '/hello',
      handler: (_, _, _) => {'hello': 'rest'},
    ),
  ]),
  observer: observer,
);

void main() {
  late Directory directory;
  late RpcHttpTls tls;
  late SecurityContext trusting;

  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('dart_orpc_tls_');
    final key = '${directory.path}/key.pem';
    final certificate = '${directory.path}/cert.pem';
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
      certificate,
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
    tls = await RpcHttpTls.fromFiles(
      certificateChain: certificate,
      privateKey: key,
    );
    trusting = SecurityContext(withTrustedRoots: false)
      ..setTrustedCertificatesBytes(tls.certificateChain);
  });

  tearDownAll(() => directory.delete(recursive: true));

  Future<(int, String)> call(Uri uri, {Object? body}) async {
    final client = HttpClient(context: trusting);
    addTearDown(() => client.close(force: true));
    final request = body == null
        ? await client.getUrl(uri)
        : (await client.postUrl(uri)
            ..headers.contentType = ContentType.json
            ..write(jsonEncode(body)));
    final response = await request.close();
    return (response.statusCode, await utf8.decodeStream(response));
  }

  group('Given an app listening with TLS', () {
    test('When RPC and REST are called over HTTPS Then both answer', () async {
      final server = await _app().listen(0, hostname: '127.0.0.1', tls: tls);
      addTearDown(() => server.close(force: true));
      final base = 'https://localhost:${server.port}';

      final rpc = await call(
        Uri.parse('$base/rpc'),
        body: {'method': 'greet.hello'},
      );
      final rest = await call(Uri.parse('$base/hello'));

      expect(rpc, (200, '{"data":{"hello":"tls"}}'));
      expect(rest, (200, '{"hello":"rest"}'));
    });

    test('When it starts Then the observer gets https URLs', () async {
      final observer = _StartedObserver();
      final server = await _app(observer: observer)
          .listen(0, hostname: '127.0.0.1', tls: tls);
      addTearDown(() => server.close(force: true));

      final rpc = observer.started!.endpoints.singleWhere(
        (e) => e.name == 'rpc',
      );
      expect(rpc.url.scheme, 'https');
    });

    test('When the PEM cannot be used Then listen throws a TlsException', () {
      expect(
        _app().listen(
          0,
          hostname: '127.0.0.1',
          tls: RpcHttpTls(
            certificateChain: tls.certificateChain,
            privateKey: utf8.encode('not a key'),
          ),
        ),
        throwsA(isA<TlsException>()),
      );
    });
  });

  group('Given an app listening with TLS and an HTTP/2 client', () {
    test('When curl calls POST /rpc over h2 Then the RPC answers', () async {
      final version = await Process.run('curl', ['-V']);
      if (version.exitCode != 0 || !'${version.stdout}'.contains('HTTP2')) {
        return markTestSkipped('curl has no HTTP/2');
      }
      final server = await _app().listen(0, hostname: '127.0.0.1', tls: tls);
      addTearDown(() => server.close(force: true));
      final certificate = '${directory.path}/cert.pem';

      final result = await Process.run('curl', [
        '--silent',
        '--http2',
        '--cacert',
        certificate,
        '--write-out',
        '\n%{http_version}',
        '-H',
        'content-type: application/json',
        '--data',
        '{"method":"greet.hello"}',
        'https://localhost:${server.port}/rpc',
      ]);

      expect(result.exitCode, 0, reason: '${result.stderr}');
      expect('${result.stdout}', '{"data":{"hello":"tls"}}\n2');
    });
  });

  group('Given an isolate server with TLS', () {
    test('When workers serve the port Then they answer over HTTPS', () async {
      final server = await RpcHttpIsolateServer.start(
        createApp: _app,
        port: 0,
        workers: 2,
        hostname: '127.0.0.1',
        tls: tls,
      );
      addTearDown(server.close);

      for (var i = 0; i < 4; i++) {
        final (status, body) = await call(
          Uri.parse('https://localhost:${server.port}/hello'),
        );
        expect((status, body), (200, '{"hello":"rest"}'));
      }
    });
  });
}

final class _StartedObserver implements RpcObserver {
  RpcObservedServer? started;

  @override
  RpcCallObservation startCall(RpcObservedCallStart start) => _Call();

  @override
  void serverStarted(RpcObservedServer server) => started = server;

  @override
  void serverStopped(RpcObservedServer server) {}

  @override
  Future<void> close() async {}
}

final class _Call implements RpcCallObservation {
  @override
  void identify(String rpcMethod) {}

  @override
  void recordError(Object error, StackTrace stackTrace) {}

  @override
  void end(RpcObservedCallEnd end) {}
}
