// A client that closes its connection while its request waits for an
// answer: the response's `done` fails, so a handler can stop.
import 'dart:async';
import 'dart:io';

import 'package:rust_http/rust_http.dart';
import 'package:test/test.dart';

void main() {
  late RustHttpServer server;
  late StreamController<HttpRequest> requests;

  setUp(() async {
    server = await RustHttpServer.bind(
      0,
      address: InternetAddress.loopbackIPv4,
    );
    requests = StreamController<HttpRequest>();
    server.listen(requests.add);
  });

  tearDown(() async {
    await server.close(force: true);
    await requests.close();
  });

  Future<Socket> sendRequest(String path) async {
    final socket = await Socket.connect(
      InternetAddress.loopbackIPv4,
      server.port,
    );
    socket.write('GET $path HTTP/1.1\r\nHost: localhost\r\n\r\n');
    await socket.flush();
    return socket;
  }

  group('Given a request that waits for its answer', () {
    test('When the client closes the connection Then done fails', () async {
      final socket = await sendRequest('/slow');
      final request = await requests.stream.first;
      final done = request.response.done;

      socket.destroy();

      await expectLater(
        done.timeout(const Duration(seconds: 5)),
        throwsA(isA<HttpException>()),
      );
    });

    test(
      'When the client leaves before done is read Then done still fails',
      () async {
        final socket = await sendRequest('/slow');
        final request = await requests.stream.first;

        socket.destroy();
        await Future<void>.delayed(const Duration(milliseconds: 300));

        await expectLater(
          request.response.done.timeout(const Duration(seconds: 5)),
          throwsA(isA<HttpException>()),
        );
        // A late answer is dropped quietly.
        request.response.write('late');
        await request.response.close().catchError((_) => request.response);
      },
    );

    test(
      'When it is answered Then done completes and stays complete',
      () async {
        final socket = await sendRequest('/fast');
        final request = await requests.stream.first;
        await Future<void>.delayed(const Duration(milliseconds: 50));

        request.response.write('ok');
        await request.response.close();
        socket.destroy();
        await Future<void>.delayed(const Duration(milliseconds: 200));

        expect(await request.response.done, same(request.response));
      },
    );
  });

  group('Given a streamed answer with nothing to send', () {
    late StreamController<List<int>> source;
    late Socket socket;
    late HttpResponse response;

    setUp(() => source = StreamController<List<int>>());
    tearDown(() async {
      socket.destroy();
      await source.close();
    });

    Future<void> startStream() async {
      socket = await sendRequest('/events');
      response = (await requests.stream.first).response;
      response.bufferOutput = false;
      unawaited(response.addStream(source.stream));
      source.add([97, 98]);
    }

    test('When the client closes the connection Then done fails', () async {
      await startStream();
      final done = expectLater(
        response.done.timeout(const Duration(seconds: 5)),
        throwsA(isA<HttpException>()),
      );
      await socket.first;

      socket.destroy();

      await done;
    });

    test(
      'When the client only stops writing Then the rest still reaches it',
      () async {
        await startStream();
        unawaited(response.done.then((_) {}, onError: (_) {}));
        final received = <int>[];
        final ended = socket.listen(received.addAll).asFuture<void>();
        await socket.flush();
        // Closes the writing side only.
        unawaited(socket.close());
        await Future<void>.delayed(const Duration(milliseconds: 300));

        source.add([99]);
        await source.close();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        unawaited(response.close().then((_) {}, onError: (_) {}));

        await ended.timeout(const Duration(seconds: 5));
        expect(
          String.fromCharCodes(received),
          endsWith('2\r\nab\r\n1\r\nc\r\n0\r\n\r\n'),
        );
      },
    );
  });
}
