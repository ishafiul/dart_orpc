import 'dart:async';
import 'dart:io';

import 'package:rust_http/rust_http.dart';
import 'package:test/test.dart';

// The test that connects destroys the socket.
// ignore_for_file: close_sinks

/// Upgrades a raw socket to a WebSocket, so the test decides when the
/// client reads.
Future<Socket> _connectRaw(int port) async {
  final socket = await Socket.connect(InternetAddress.loopbackIPv4, port);
  socket.write(
    'GET / HTTP/1.1\r\n'
    'Host: localhost:$port\r\n'
    'Connection: Upgrade\r\n'
    'Upgrade: websocket\r\n'
    'Sec-WebSocket-Version: 13\r\n'
    'Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\n'
    '\r\n',
  );
  return socket;
}

void main() {
  group('Given a WebSocket and no open request', () {
    late RustHttpServer server;
    late WebSocket socket;

    setUp(() async {
      server = await RustHttpServer.bind(
        0,
        address: InternetAddress.loopbackIPv4,
      );
      final upgraded = Completer<WebSocket>();
      server.listen(
        (request) => upgraded.complete(RustWebSocket.upgrade(request)),
      );
      final client = await _connectRaw(server.port);
      addTearDown(client.destroy);
      socket = await upgraded.future;
    });

    tearDown(() => server.close(force: true));

    test('When it sends message after message Then the isolate does not wait '
        'for requests after each', () async {
      const messages = 1000;
      final watch = Stopwatch()..start();
      for (var i = 0; i < messages; i++) {
        socket.add('$i');
        await Future<void>.delayed(Duration.zero);
      }

      // The wait would be 1 ms each.
      expect(watch.elapsedMilliseconds, lessThan(messages));
    });
  });
}
