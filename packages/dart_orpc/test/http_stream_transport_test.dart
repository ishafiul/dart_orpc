import 'dart:async';
import 'dart:convert';

import 'package:dart_orpc/dart_orpc.dart';
import 'package:http/http.dart' as http;
import 'package:test/test.dart';

const _countMetadata = ProcedureMetadata(
  rpcMethod: 'count.up',
  controllerNamespace: 'count',
  methodName: 'up',
  outputTypeCode: 'int',
  kind: RpcProcedureKind.serverStream,
);

const _echoMetadata = ProcedureMetadata(
  rpcMethod: 'meta.echo',
  controllerNamespace: 'meta',
  methodName: 'echo',
  outputTypeCode: 'dynamic',
);

RpcStreamProcedure<int, int> _countProcedure({
  List<RpcGuard> guards = const [],
  void Function()? onCancel,
}) => RpcStreamProcedure<int, int>(
  method: 'count.up',
  metadata: _countMetadata,
  guards: guards,
  decodeInput: (raw) => expectJsonObject(raw, context: 'input')['to']! as int,
  encodeOutput: (value) => value,
  handler: (context, to) {
    if (to < 0) throw RpcException.badRequest('to must not be negative.');
    if (to == 0) {
      // Never ends on its own, so the test can cancel it.
      final controller = StreamController<int>(onCancel: onCancel);
      controller.add(0);
      return controller.stream;
    }
    return Stream.fromIterable([for (var i = 1; i <= to; i++) i]);
  },
);

final class _BearerGuard implements RpcGuard {
  const _BearerGuard();

  @override
  FutureOr<void> canActivate(RpcGuardContext context) {
    final header = context.rpcContext.headers['authorization'];
    if (header != 'Bearer secret') {
      throw RpcException.unauthorized('Sign in first.');
    }
  }
}

void main() {
  group('Given a server stream over HTTP', () {
    late RpcHttpServer server;
    late String baseUrl;
    late Completer<void> cancelled;

    setUp(() async {
      cancelled = Completer<void>();
      final app = RpcHttpApp(
        procedures: RpcProcedureRegistry([
          _countProcedure(onCancel: cancelled.complete),
          RpcProcedure<JsonObject, JsonObject>(
            method: 'meta.echo',
            metadata: _echoMetadata,
            decodeInput: (raw) => expectJsonObject(raw, context: 'input'),
            encodeOutput: (output) => output,
            handler: (_, input) => input,
          ),
          RpcStreamProcedure<int, int>(
            method: 'secure.count',
            metadata: _countMetadata,
            guards: const [_BearerGuard()],
            decodeInput: (_) => 0,
            encodeOutput: (value) => value,
            handler: (_, _) => Stream.value(42),
          ),
        ]),
        // The server notices a client that went away on its next write.
        sseHeartbeatInterval: const Duration(milliseconds: 20),
      );
      server = await app.listen(0, hostname: '127.0.0.1');
      baseUrl = 'http://127.0.0.1:${server.port}';
    });

    tearDown(() => server.close(force: true));

    test('When POST /rpc/{method} asks for text/event-stream Then the events '
        'arrive as SSE and the stream completes', () async {
      final response = await http.post(
        Uri.parse('$baseUrl/rpc/count.up'),
        headers: {
          'content-type': 'application/json',
          'accept': 'text/event-stream',
        },
        body: jsonEncode({'to': 2}),
      );

      expect(response.statusCode, 200);
      expect(response.headers['content-type'], startsWith('text/event-stream'));
      // Heartbeat comments may come between the events.
      final body = response.body.replaceAll(': dart-orpc-ping\n\n', '');
      expect(
        body,
        'data: 1\n\ndata: 2\n\nevent: dart-orpc-complete\ndata: {}\n\n',
      );
    });

    test('When a server stream is called without asking for SSE Then it is '
        'still refused as a unary call', () async {
      final response = await http.post(
        Uri.parse('$baseUrl/rpc/count.up'),
        headers: {'content-type': 'application/json'},
        body: jsonEncode({'to': 2}),
      );

      expect(response.statusCode, 400);
    });

    test('When a unary procedure asks for SSE Then it answers with the JSON '
        'envelope', () async {
      final response = await http.post(
        Uri.parse('$baseUrl/rpc/meta.echo'),
        headers: {
          'content-type': 'application/json',
          'accept': 'text/event-stream',
        },
        body: jsonEncode({'a': 1}),
      );

      expect(jsonDecode(response.body), {
        'data': {'a': 1},
      });
    });

    test('When HttpRpcTransport subscribes Then it emits every event and '
        'serves unary calls too', () async {
      final transport = HttpRpcTransport(baseUrl: baseUrl);
      addTearDown(transport.close);
      final transports = RpcClientTransports.duplex(transport);

      final events = await transports
          .requireStreaming('count.up')
          .subscribe(const RpcRequest(method: 'count.up', input: {'to': 3}))
          .toList();
      final echoed = await transports
          .requireUnary('meta.echo')
          .send(const RpcRequest(method: 'meta.echo', input: {'b': 2}));

      expect(events, [1, 2, 3]);
      expect(echoed, {'b': 2});
    });

    test(
      'When the procedure fails Then the stream ends with its RpcException',
      () async {
        final transport = HttpRpcTransport(baseUrl: baseUrl);
        addTearDown(transport.close);

        final call = transport
            .subscribe(const RpcRequest(method: 'count.up', input: {'to': -1}))
            .toList();

        await expectLater(
          call,
          throwsA(
            isA<RpcException>()
                .having((e) => e.code, 'code', RpcErrorCode.badRequest)
                .having((e) => e.message, 'message', contains('negative')),
          ),
        );
      },
    );

    test(
      'When a guard needs a bearer token Then the transport sends it',
      () async {
        final anonymous = HttpRpcTransport(baseUrl: baseUrl);
        final signedIn = HttpRpcTransport(
          baseUrl: baseUrl,
          bearerTokenProvider: () => 'secret',
        );
        addTearDown(anonymous.close);
        addTearDown(signedIn.close);
        const request = RpcRequest(method: 'secure.count');

        await expectLater(
          anonymous.subscribe(request).toList(),
          throwsA(
            isA<RpcException>().having(
              (e) => e.code,
              'code',
              RpcErrorCode.unauthorized,
            ),
          ),
        );
        expect(await signedIn.subscribe(request).toList(), [42]);
      },
    );

    test('When the subscription is cancelled Then the server stream is '
        'cancelled', () async {
      final transport = HttpRpcTransport(baseUrl: baseUrl);
      addTearDown(transport.close);

      final first = await transport
          .subscribe(const RpcRequest(method: 'count.up', input: {'to': 0}))
          .first;

      expect(first, 0);
      await cancelled.future.timeout(const Duration(seconds: 5));
    });
  });
}
