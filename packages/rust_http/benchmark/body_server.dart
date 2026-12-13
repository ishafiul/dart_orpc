// A server for benchmark/run.sh: request bodies and async handlers.
//
//   dart run benchmark/body_server.dart <port> [rust|io] [stream]
//
// Routes:
// - POST /len         reads the body, answers with its length.
// - POST /len-delay   reads the body, waits [_delay], answers its length.
// - GET  /delay       waits [_delay], answers "ok".
// - anything else     answers "ok".
import 'dart:async';
import 'dart:io';

import 'package:rust_http/rust_http.dart';

const Duration _delay = Duration(milliseconds: 2);

Future<void> main(List<String> arguments) async {
  final port = arguments.isEmpty ? 8080 : int.parse(arguments.first);
  final useDartIo = arguments.length > 1 && arguments[1] == 'io';
  final stream = arguments.length > 2 && arguments[2] == 'stream';
  final HttpServer server = useDartIo
      ? await HttpServer.bind(InternetAddress.loopbackIPv4, port, shared: true)
      : await RustHttpServer.bind(
          port,
          address: '127.0.0.1',
          streamRequestBodies: stream,
        );
  stdout.writeln(
    '${useDartIo ? 'dart:io' : 'rust_http'}${stream ? ' (stream)' : ''} '
    'on ${server.port}',
  );
  ProcessSignal.sigterm.watch().listen((_) => exit(0));
  server.listen(_handle);
}

Future<void> _handle(HttpRequest request) async {
  final response = request.response;
  switch (request.uri.path) {
    case '/len':
      response.write(await _length(request));
    case '/len-delay':
      final length = await _length(request);
      await Future<void>.delayed(_delay);
      response.write(length);
    case '/delay':
      await Future<void>.delayed(_delay);
      response.write('ok');
    default:
      response.write('ok');
  }
  await response.close();
}

Future<int> _length(HttpRequest request) async {
  var length = 0;
  await for (final chunk in request) {
    // Touch every chunk, like a decoder would.
    length += chunk.length + (chunk.isEmpty ? 0 : chunk.last & 0);
  }
  return length;
}
