import 'dart:async';
import 'dart:io';

import 'package:rust_http/rust_http.dart';
import 'package:test/test.dart';

// The test that connects destroys the socket.
// ignore_for_file: close_sinks, cancel_subscriptions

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
    late StreamSubscription<List<int>> client;
    var received = 0;

    setUp(() async {
      server = await RustHttpServer.bind(
        0,
        address: InternetAddress.loopbackIPv4,
      );
      final upgraded = Completer<WebSocket>();
      server.listen(
        (request) => upgraded.complete(RustWebSocket.upgrade(request)),
      );
      final raw = await _connectRaw(server.port);
      addTearDown(raw.destroy);
      received = 0;
      client = raw.listen((bytes) => received += bytes.length);
      socket = await upgraded.future;
    });

    tearDown(() => server.close(force: true));

    test('When it sends message after message Then the isolate does not wait '
        'for requests after each', () async {
      const messages = 1000;
      // Its reads would end each wait.
      client.pause();
      final watch = Stopwatch()..start();
      for (var i = 0; i < messages; i++) {
        socket.add('$i');
        await Future<void>.delayed(Duration.zero);
      }

      // The wait would be 1 ms each.
      expect(watch.elapsedMilliseconds, lessThan(messages));
    });

    test('When the client stops reading Then addStream pauses its source '
        'until the client reads on', () async {
      const messages = 2000;
      const size = 10 * 1024;
      final message = 'x' * size;
      var produced = 0;
      Stream<String> source() async* {
        for (var i = 0; i < messages; i++) {
          produced++;
          yield message;
        }
      }

      client.pause();
      final sent = socket.addStream(source());
      await _settled(() => produced);

      expect(produced, lessThan(messages));
      expect(socket.readyState, WebSocket.open);

      client.resume();
      await sent.timeout(const Duration(seconds: 20));
      await _settled(() => received);

      expect(received, greaterThan(messages * size));
      expect(socket.readyState, WebSocket.open);
    });

    test(
      'When it is closed while addStream waits Then addStream ends',
      () async {
        client.pause();
        final sent = socket.addStream(
          Stream.fromIterable(List.filled(2000, 'x' * 10240)),
        );
        await Future<void>.delayed(const Duration(milliseconds: 200));

        await socket.close();

        await sent.timeout(const Duration(seconds: 5));
      },
    );
  });
}

/// Waits until [value] stays the same for a while.
Future<void> _settled(int Function() value) async {
  int before;
  do {
    before = value();
    await Future<void>.delayed(const Duration(milliseconds: 300));
  } while (value() != before);
}
