// A handler that does not read, or reads slowly: the client has to wait,
// so what it sends does not fill the memory.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:rust_http/rust_http.dart';
import 'package:test/test.dart';

// Tear-downs destroy the sockets, and their subscriptions end with them.
// ignore_for_file: close_sinks, cancel_subscriptions

/// More than the buffers of both sockets and the server together.
const int _size = 64 * 1024 * 1024;
final Uint8List _part = Uint8List(64 * 1024);

/// Sends [_size] bytes in parts, each wrapped by a frame head, as fast as the
/// server takes them.
final class _Sender {
  _Sender(this._socket, [this._frame]);

  final Socket _socket;
  final List<int>? _frame;
  int sent = 0;

  Future<void> run() => _socket
      .addStream(() async* {
        while (sent < _size) {
          sent += _part.length;
          if (_frame case final frame?) yield frame;
          yield _part;
        }
      }())
      .then<void>((_) {}, onError: (Object _) {});
}

/// Waits until [value] stays the same for a while.
Future<void> _settled(int Function() value) async {
  int before;
  do {
    before = value();
    await Future<void>.delayed(const Duration(milliseconds: 300));
  } while (value() != before);
}

void main() {
  late RustHttpServer server;
  late StreamController<HttpRequest> requests;

  setUp(() async {
    server = await RustHttpServer.bind(
      0,
      address: InternetAddress.loopbackIPv4,
      maxBodySize: _size,
      streamRequestBodies: true,
      bodyTimeout: const Duration(milliseconds: 500),
    );
    requests = StreamController<HttpRequest>();
    server.listen(requests.add);
  });

  tearDown(() async {
    await server.close(force: true);
    await requests.close();
  });

  Future<Socket> connect(String head) async {
    final socket = await Socket.connect(
      InternetAddress.loopbackIPv4,
      server.port,
    );
    addTearDown(socket.destroy);
    socket.write('$head\r\nHost: localhost\r\n');
    return socket;
  }

  Future<(_Sender, HttpRequest, Socket)> upload() async {
    final socket = await connect('POST / HTTP/1.1');
    socket.write('Content-Length: $_size\r\n\r\n');
    final sender = _Sender(socket);
    unawaited(sender.run());
    return (sender, await requests.stream.first, socket);
  }

  group('Given a big streamed request body', () {
    test('When the handler does not read it Then the client waits, and the '
        'body is whole later', () async {
      final (sender, request, socket) = await upload();
      socket.listen(null, onError: (_) {});
      await _settled(() => sender.sent);

      expect(sender.sent, lessThan(_size ~/ 2));

      // The wait is longer than the body timeout, which is the client's.
      var received = 0;
      await for (final chunk in request) {
        received += chunk.length;
      }
      expect(received, _size);
    });

    test(
      'When the handler pauses in the middle Then the client waits',
      () async {
        final (sender, request, socket) = await upload();
        socket.listen(null, onError: (_) {});
        var received = 0;
        final done = Completer<void>();
        late final StreamSubscription<Uint8List> body;
        body = request.listen((chunk) {
          if (received == 0) body.pause();
          received += chunk.length;
        }, onDone: done.complete);
        await _settled(() => sender.sent);

        expect(sender.sent, lessThan(_size ~/ 2));

        body.resume();
        await done.future.timeout(const Duration(seconds: 20));
        expect(received, _size);
      },
    );

    test('When it is answered without reading Then the rest is dropped and '
        'the connection goes on', () async {
      final (sender, request, socket) = await upload();
      final answers = StringBuffer();
      socket.listen((bytes) => answers.write(String.fromCharCodes(bytes)));
      await _settled(() => sender.sent);

      request.response.write('no thanks');
      await request.response.close();
      await _settled(() => sender.sent);

      expect(sender.sent, _size);
      expect('$answers', contains('no thanks'));
      await expectLater(request.toList(), throwsA(isA<HttpException>()));
    });

    test('When the handler cancels the body Then the client goes on', () async {
      final (sender, request, socket) = await upload();
      socket.listen(null, onError: (_) {});

      await request.first;
      await _settled(() => sender.sent);

      expect(sender.sent, _size);
      await request.response.close();
    });
  });

  group('Given a WebSocket client that sends a lot', () {
    late _Sender sender;
    late WebSocket socket;

    setUp(() async {
      final raw = await connect('GET / HTTP/1.1');
      raw
        ..write('Connection: Upgrade\r\nUpgrade: websocket\r\n')
        ..write('Sec-WebSocket-Version: 13\r\n')
        ..write('Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\n\r\n');
      final open = Completer<void>();
      raw.listen((_) {
        if (!open.isCompleted) open.complete();
      }, onError: (_) {});
      socket = await RustWebSocket.upgrade(await requests.stream.first);
      await open.future;
      // A masked binary frame of one part, with a mask of zeros.
      final length = ByteData(8)..setUint64(0, _part.length);
      sender = _Sender(raw, [
        0x82,
        0xff,
        ...length.buffer.asUint8List(),
        ...[0, 0, 0, 0],
      ]);
      unawaited(sender.run());
      await _settled(() => sender.sent);
    });

    test('When nothing listens Then the client waits, and every message '
        'comes later', () async {
      expect(sender.sent, lessThan(_size ~/ 2));

      final messages = await socket.take(_size ~/ _part.length).toList();

      expect(messages, everyElement(hasLength(_part.length)));
    });

    test(
      'When the server closes it Then the client is not kept waiting',
      () async {
        socket.listen(null).pause();
        await socket.close();
        await _settled(() => sender.sent);

        expect(sender.sent, _size);
      },
    );
  });
}
