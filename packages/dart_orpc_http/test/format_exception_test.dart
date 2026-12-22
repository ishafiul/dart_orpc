import 'dart:convert';
import 'dart:io';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:test/test.dart';

void main() {
  group('Given a listening app', () {
    late RpcHttpServer server;
    late List<Object> errors;

    setUp(() async {
      errors = [];
      server = await RpcHttpApp(
        procedures: RpcProcedureRegistry(const []),
        middleware: [
          (next) =>
              (request) => request.path == '/bug'
              ? throw const FormatException('not a number')
              : next(request),
        ],
        serverOptions: RpcHttpServerOptions(
          onError: (event) => errors.add(event.error),
        ),
      ).listen(0, hostname: '127.0.0.1');
    });

    tearDown(() => server.close(force: true));

    /// The status and error of `GET [target]`, sent as it is.
    Future<(int, Map<String, Object?>)> get(String target) async {
      final socket = await Socket.connect('127.0.0.1', server.port);
      socket.write(
        'GET $target HTTP/1.1\r\nhost: localhost\r\nconnection: close\r\n\r\n',
      );
      final answer = await utf8.decodeStream(socket);
      final body = jsonDecode(answer.substring(answer.indexOf('{')));
      return (
        int.parse(answer.split(' ')[1]),
        (body as Map)['error'] as Map<String, Object?>,
      );
    }

    test('When middleware throws a FormatException Then it is an internal '
        'error', () async {
      final (status, error) = await get('/bug');

      expect(status, HttpStatus.internalServerError);
      expect(error['code'], 'INTERNAL_ERROR');
      expect(errors, [isA<FormatException>()]);
    });

    test('When an escape in the query is not UTF-8 Then the query is a bad '
        'request', () async {
      final (status, error) = await get('/any?a=%ff');

      expect(status, HttpStatus.badRequest);
      expect(error['message'], 'Request query is malformed.');
    });
  });
}
