import 'dart:convert';
import 'dart:io';

import 'package:dart_orpc_client/dart_orpc_client.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

void main() {
  final file = RpcFile(
    filename: 'a.png',
    bytes: [137, 80, 78, 71],
    contentType: 'image/png',
  );

  group('Given an HttpRpcTransport', () {
    late http.Request sent;
    late HttpRpcTransport transport;

    setUp(() {
      transport = HttpRpcTransport(
        baseUrl: 'http://example.test',
        headers: const {'Content-Type': 'application/vnd.custom+json'},
        client: MockClient((request) async {
          sent = request;
          return http.Response(jsonEncode({'data': 'ok'}), 200);
        }),
      );
    });

    test('When the input holds a file then the request is multipart and decodes back to the input', () async {
      await transport.send(
        RpcRequest(
          method: 'files.upload',
          input: {'title': 'Logo', 'file': file},
        ),
      );

      final contentType = sent.headers['content-type']!;
      final envelope =
          RpcMultipart.decode(contentType, sent.bodyBytes)!
              as Map<String, Object?>;
      final input = envelope['input']! as Map<String, Object?>;
      final received = input['file']! as RpcFile;

      expect(contentType, startsWith('multipart/form-data; boundary='));
      expect(envelope['method'], 'files.upload');
      expect(input['title'], 'Logo');
      expect(received.filename, 'a.png');
      expect(received.contentType, 'image/png');
      expect(received.bytes, file.bytes);
    });

    test('When the input holds no file then the request stays JSON with the configured content type', () async {
      await transport.send(
        const RpcRequest(method: 'files.list', input: {'page': 1}),
      );

      expect(sent.headers['content-type'], 'application/vnd.custom+json');
      expect(jsonDecode(sent.body), {
        'method': 'files.list',
        'input': {'page': 1},
      });
    });
  });

  test('Given a WebSocket transport When the input holds a file Then the call fails with an encoding error that names HttpRpcTransport', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      await WebSocketTransformer.upgrade(
        request,
        protocolSelector: (_) => rpcWebSocketSubprotocol,
      );
    });
    final transport = await WebSocketRpcTransport.connect(
      Uri.parse('ws://127.0.0.1:${server.port}/rpc/ws'),
    );
    addTearDown(transport.close);

    await expectLater(
      transport.send(RpcRequest(method: 'files.upload', input: {'file': file})),
      throwsA(
        isA<RpcClientException>()
            .having((error) => error.kind, 'kind', RpcClientErrorKind.encoding)
            .having(
              (error) => error.message,
              'message',
              contains('HttpRpcTransport'),
            ),
      ),
    );
    expect(transport.pendingCalls, 0);
  });
}
