// serve <server>: the benchmark routes on port 18098, on one isolate.
//   rust_http   a plain dart:io handler on RustHttpServer
//   relic       a Relic router on relic_native
//   shelf       a shelf_router router on dart:io
//
// GET /plaintext answers `Hello, World!`. GET /headers reads what a page
// handler reads on a browser request (the user agent, the languages and
// the session cookie) and answers their sizes as text.
//
// rust_http also answers POST /upload: it reads the whole body and answers
// its length. Port 18098 buffers request bodies; a second server on port
// 18099 streams them (`streamRequestBodies`), for the upload_stream
// workload.
import 'dart:async';
import 'dart:io';

import 'package:relic/relic.dart';
import 'package:relic_native/relic_native.dart';
import 'package:rust_http/rust_http.dart';
import 'package:shelf/shelf.dart' as shelf;
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart' as shelf_router;

const _port = 18098;
const _streamPort = 18099;
const _hello = 'Hello, World!';

Future<void> main(List<String> args) async {
  final server = args.single;
  switch (server) {
    case 'rust_http':
      final http = await RustHttpServer.bind(
        _port,
        address: InternetAddress.loopbackIPv4,
      );
      http.listen(_handle);
      final streaming = await RustHttpServer.bind(
        _streamPort,
        address: InternetAddress.loopbackIPv4,
        streamRequestBodies: true,
      );
      streaming.listen(_handle);
    case 'relic':
      final app = RelicApp()
        ..get('/plaintext', (req) => Response.ok(body: Body.fromString(_hello)))
        ..get('/headers', (req) {
          final agent = req.headers.userAgent ?? '';
          final languages = req.headers.acceptLanguage?.values.length ?? 0;
          final session = req.headers.cookie?.cookies
              .where((c) => c.name == 'session')
              .firstOrNull
              ?.value;
          return Response.ok(
            body: Body.fromString(_sizes(agent, languages, session)),
          );
        });
      await app.serveNative(port: _port);
    case 'shelf':
      final router = shelf_router.Router()
        ..get('/plaintext', (shelf.Request req) => shelf.Response.ok(_hello))
        ..get('/headers', (shelf.Request req) {
          // shelf hands out strings, so this splits them.
          final agent = req.headers['user-agent'] ?? '';
          final languages =
              req.headers['accept-language']?.split(',').length ?? 0;
          final session = cookie(req.headers['cookie'], 'session');
          return shelf.Response.ok(_sizes(agent, languages, session));
        });
      await shelf_io.serve(router.call, InternetAddress.loopbackIPv4, _port);
    default:
      throw ArgumentError.value(server, 'server');
  }
  stdout.writeln('ready $server');
  await ProcessSignal.sigterm.watch().first;
  exit(0);
}

void _handle(HttpRequest request) {
  final response = request.response;
  switch (request.uri.path) {
    case '/plaintext':
      response.headers.contentType = ContentType.text;
      response.write(_hello);
    case '/headers':
      final agent = request.headers.value('user-agent') ?? '';
      final languages =
          request.headers.value('accept-language')?.split(',').length ?? 0;
      String? session;
      for (final c in request.cookies) {
        if (c.name == 'session') session = c.value;
      }
      response.headers.contentType = ContentType.text;
      response.write(_sizes(agent, languages, session));
    case '/upload':
      unawaited(_upload(request));
      return;
    default:
      response.statusCode = HttpStatus.notFound;
  }
  response.close();
}

/// Reads the whole body, as a handler that stores an upload does, and
/// answers its length.
Future<void> _upload(HttpRequest request) async {
  var length = 0;
  await for (final chunk in request) {
    length += chunk.length;
  }
  request.response
    ..headers.contentType = ContentType.text
    ..write(length);
  await request.response.close();
}

String _sizes(String agent, int languages, String? session) =>
    '${agent.length} $languages ${session?.length ?? 0}';

/// The value of cookie [name] in a Cookie [header].
String? cookie(String? header, String name) {
  if (header == null) return null;
  for (final pair in header.split(';')) {
    final at = pair.indexOf('=');
    if (at > 0 && pair.substring(0, at).trim() == name) {
      return pair.substring(at + 1).trim();
    }
  }
  return null;
}
