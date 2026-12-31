import 'dart:io';

import 'package:rust_http/rust_http.dart';

/// Serves "Hello World" at http://127.0.0.1:3000.
///
/// The server implements the `dart:io` `HttpServer` API, so the handler is the
/// same as for `HttpServer.bind`.
Future<void> main() async {
  final server = await RustHttpServer.bind(3000, address: '127.0.0.1');
  stdout.writeln('Listening on port ${server.port}');
  await for (final request in server) {
    request.response.write('Hello World');
    await request.response.close();
  }
}
