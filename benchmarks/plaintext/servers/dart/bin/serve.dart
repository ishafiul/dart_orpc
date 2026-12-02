// serve <server>: answers GET /plaintext with `Hello, World!` on port 18098,
// on one isolate.
//   rust_http   a plain dart:io handler on RustHttpServer
//   relic       a Relic router on relic_native
//   shelf       a shelf_router route on dart:io
import 'dart:io';

import 'package:relic/relic.dart';
import 'package:relic_native/relic_native.dart';
import 'package:rust_http/rust_http.dart';
import 'package:shelf/shelf.dart' as shelf;
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart' as shelf_router;

const _port = 18098;
const _hello = 'Hello, World!';

Future<void> main(List<String> args) async {
  final server = args.single;
  switch (server) {
    case 'rust_http':
      final http = await RustHttpServer.bind(
        _port,
        address: InternetAddress.loopbackIPv4,
      );
      http.listen(_plaintext);
    case 'relic':
      final app = RelicApp()
        ..get(
          '/plaintext',
          (req) => Response.ok(body: Body.fromString(_hello)),
        );
      await app.serveNative(port: _port);
    case 'shelf':
      final router = shelf_router.Router()
        ..get('/plaintext', (shelf.Request req) => shelf.Response.ok(_hello));
      await shelf_io.serve(router.call, InternetAddress.loopbackIPv4, _port);
    default:
      throw ArgumentError.value(server, 'server');
  }
  stdout.writeln('ready $server');
  await ProcessSignal.sigterm.watch().first;
  exit(0);
}

void _plaintext(HttpRequest request) {
  final response = request.response;
  if (request.uri.path == '/plaintext') {
    response.headers.contentType = ContentType.text;
    response.write(_hello);
  } else {
    response.statusCode = HttpStatus.notFound;
  }
  response.close();
}
