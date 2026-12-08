// RustHttpServer.bindSecure: HTTPS and WSS served by Rust, talked to with
// dart:io clients. The certificate is made with the openssl tool at test
// time, so no private key is checked in.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:rust_http/rust_http.dart';
import 'package:test/test.dart';

void main() {
  late Directory directory;
  late RustHttpTls tls;
  late SecurityContext trusting;

  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('rust_http_tls_');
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
      // Apple's verifier, which dart:io uses on macOS, wants these on a
      // TLS server certificate.
      '-addext',
      'extendedKeyUsage=serverAuth',
      '-addext',
      'keyUsage=digitalSignature',
    ]);
    if (made.exitCode != 0) fail('openssl failed: ${made.stderr}');
    tls = await RustHttpTls.fromFiles(
      certificateChain: certificate,
      privateKey: key,
    );
    trusting = SecurityContext(withTrustedRoots: false)
      ..setTrustedCertificatesBytes(tls.certificateChain);
  });

  tearDownAll(() => directory.delete(recursive: true));

  Future<RustHttpServer> serve(
    void Function(HttpRequest request) handle,
  ) async {
    final server = await RustHttpServer.bindSecure(
      0,
      address: InternetAddress.loopbackIPv4,
      tls: tls,
    );
    addTearDown(() => server.close(force: true));
    server.listen(handle);
    return server;
  }

  HttpClient client() {
    final client = HttpClient(context: trusting);
    addTearDown(() => client.close(force: true));
    return client;
  }

  group('Given a server bound with bindSecure', () {
    test('When an HTTPS client asks Then it is answered over TLS', () async {
      final server = await serve((request) {
        request.response
          ..headers.contentType = ContentType.text
          ..write('secure ${request.uri.path}');
        unawaited(request.response.close());
      });

      final request = await client().getUrl(
        Uri.parse('https://localhost:${server.port}/hello'),
      );
      final response = await request.close();

      expect(response.statusCode, 200);
      expect(await utf8.decodeStream(response), 'secure /hello');
      expect(response.certificate?.subject, contains('localhost'));
    });

    test(
      'When one connection sends several big bodies Then each is echoed',
      () async {
        final server = await serve((request) async {
          final body = await request.fold<List<int>>(
            [],
            (all, chunk) => all..addAll(chunk),
          );
          request.response.add(body);
          await request.response.close();
        });
        final http = client();
        final body = List<int>.generate(300000, (i) => i % 251);

        for (var round = 0; round < 3; round++) {
          final request = await http.postUrl(
            Uri.parse('https://localhost:${server.port}/echo'),
          );
          request.add(body);
          final response = await request.close();
          final echoed = await response.fold<List<int>>(
            [],
            (all, chunk) => all..addAll(chunk),
          );
          expect(echoed, body, reason: 'round $round');
        }
      },
    );

    test(
      'When a WebSocket connects over wss Then messages go both ways',
      () async {
        final server = await serve((request) async {
          final socket = await RustWebSocket.upgrade(request);
          addTearDown(socket.close);
          socket.listen(socket.add);
        });

        final socket = await WebSocket.connect(
          'wss://localhost:${server.port}/ws',
          customClient: client(),
        );
        addTearDown(socket.close);
        socket.add('over wss');

        expect(await socket.first, 'over wss');
      },
    );

    test('When a client speaks plain HTTP Then it gets no answer', () async {
      final server = await serve((request) => request.response.close());

      final socket = await Socket.connect(
        InternetAddress.loopbackIPv4,
        server.port,
      );
      addTearDown(socket.destroy);
      socket.write('GET / HTTP/1.1\r\nHost: localhost\r\n\r\n');
      final answer = await socket
          .fold<List<int>>([], (all, chunk) => all..addAll(chunk))
          .timeout(const Duration(seconds: 5));

      expect(latin1.decode(answer), isNot(contains('HTTP/1.1')));
    });
  });

  group('Given PEM that cannot be used', () {
    test(
      'When the certificate is missing Then bindSecure throws a TlsException',
      () {
        expect(
          RustHttpServer.bindSecure(
            0,
            tls: RustHttpTls(
              certificateChain: const [],
              privateKey: tls.privateKey,
            ),
          ),
          throwsA(isA<TlsException>()),
        );
      },
    );

    test('When the key is not PEM Then bindSecure throws a TlsException', () {
      expect(
        RustHttpServer.bindSecure(
          0,
          tls: RustHttpTls(
            certificateChain: tls.certificateChain,
            privateKey: utf8.encode('not a key'),
          ),
        ),
        throwsA(isA<TlsException>()),
      );
    });
  });
}
