import 'dart:convert';
import 'dart:io';

import 'package:basic_app/test_support/note_module.orpc.dart';
import 'package:dart_orpc/dart_orpc.dart';
import 'package:test/test.dart';

const _me = 'ann';
const _other = 'bob';

void main() {
  group('Given a guard that checks who owns the input', () {
    late Uri baseUri;
    late HttpClient httpClient;

    setUpAll(() async {
      final app = await const NoteModule().buildRpcApp();
      final server = await app.listen(
        0,
        hostname: InternetAddress.loopbackIPv4.address,
      );
      addTearDown(() => server.close(gracePeriod: const Duration(seconds: 1)));
      baseUri = Uri.parse('http://${server.address.address}:${server.port}');
      httpClient = HttpClient();
      addTearDown(() => httpClient.close(force: true));
    });

    Future<(int, String)> send(
      String method,
      String path, [
      Object? body,
    ]) async {
      final request = await httpClient.openUrl(method, baseUri.resolve(path));
      request.headers.set(noteUserHeader, _me);
      if (body != null) {
        request.headers.contentType = ContentType.json;
        request.write(jsonEncode(body));
      }
      final response = await request.close();
      return (response.statusCode, await utf8.decodeStream(response));
    }

    final calls = <String, Future<(int, String)> Function(String owner)>{
      'RPC': (owner) => send('POST', '/rpc', {
        'method': 'note.read',
        'input': {'owner': owner},
      }),
      'REST GET': (owner) => send('GET', '/notes/$owner'),
      'REST POST': (owner) => send('POST', '/notes', {'owner': owner}),
      'SSE': (owner) => send('GET', '/notes/$owner/events'),
    };
    for (final MapEntry(key: name, value: call) in calls.entries) {
      test('When the input is mine over $name Then the call runs', () async {
        final (status, body) = await call(_me);

        expect(status, HttpStatus.ok);
        expect(body, contains('note of $_me'));
      });

      test('When it is not over $name Then it is FORBIDDEN', () async {
        final (status, body) = await call(_other);

        expect(status, HttpStatus.forbidden);
        expect(body, contains(RpcErrorCode.forbidden.wireName));
      });
    }
  });
}
