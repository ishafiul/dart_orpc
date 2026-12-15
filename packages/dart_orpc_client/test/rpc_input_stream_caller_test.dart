import 'dart:async';

import 'package:dart_orpc_client/dart_orpc_client.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:test/test.dart';

void main() {
  group('Given RpcClientTransports selecting an input-streaming transport', () {
    test('When the streaming transport streams inputs then it is returned', () {
      final transport = _FakeInputStreamTransport();
      final transports = RpcClientTransports.split(
        unary: HttpRpcTransport(baseUrl: 'http://localhost'),
        streaming: transport,
      );

      expect(transports.requireInputStreaming('chat.talk'), same(transport));
    });

    test('When the streaming transport only streams outputs then a configuration error names the method', () {
      final transports = RpcClientTransports.streaming(
        _FakeOutputStreamTransport(),
      );

      expect(
        () => transports.requireInputStreaming('chat.talk'),
        throwsA(
          isA<RpcClientConfigurationException>().having(
            (error) => error.message,
            'message',
            allOf(contains('chat.talk'), contains('RpcInputStreamTransport')),
          ),
        ),
      );
    });

    test('When there is no streaming transport then a configuration error is thrown', () {
      final transports = RpcClientTransports.unary(
        HttpRpcTransport(baseUrl: 'http://localhost'),
      );

      expect(
        () => transports.requireInputStreaming('chat.talk'),
        throwsA(isA<RpcClientConfigurationException>()),
      );
    });
  });

  group('Given an RpcInputStreamCaller', () {
    late _FakeInputStreamTransport transport;
    late RpcInputStreamCaller caller;

    setUp(() {
      transport = _FakeInputStreamTransport();
      caller = RpcInputStreamCaller(transport);
    });

    test('When a client stream answers then its result is decoded', () async {
      transport.outputs = Stream.value({'total': 3});

      final total = await caller.clientStream(
        method: 'math.sum',
        inputs: const Stream.empty(),
        decode: (data) => (data! as JsonObject)['total']! as int,
      );

      expect(total, 3);
      expect(transport.calls, ['clientStream math.sum']);
    });

    test(
      'When a bidirectional output does not decode then the stream fails',
      () async {
        transport.outputs = Stream.fromIterable([1, 'two']);

        final outputs = caller.bidiStream(
          method: 'chat.talk',
          inputs: const Stream.empty(),
          decode: (data) => data! as int,
        );

        await expectLater(
          outputs,
          emitsInOrder([
            1,
            emitsError(
              isA<RpcClientException>().having(
                (error) => error.kind,
                'kind',
                RpcClientErrorKind.decoding,
              ),
            ),
            emitsDone,
          ]),
        );
        expect(transport.calls, ['bidiStream chat.talk']);
      },
    );

    test('When per-call headers are given then the call fails without reaching the transport', () async {
      final result = caller.clientStream(
        method: 'math.sum',
        inputs: const Stream.empty(),
        options: const RpcCallOptions(headers: {'x-trace': '1'}),
        decode: (data) => data,
      );

      await expectLater(
        result,
        throwsA(isA<RpcClientConfigurationException>()),
      );
      expect(transport.calls, isEmpty);
    });
  });
}

final class _FakeInputStreamTransport
    implements RpcStreamTransport, RpcInputStreamTransport {
  final calls = <String>[];
  Stream<Object?> outputs = const Stream.empty();

  @override
  Stream<Object?> clientStream(String method, Stream<Object?> inputs) {
    calls.add('clientStream $method');
    return outputs;
  }

  @override
  Stream<Object?> bidiStream(String method, Stream<Object?> inputs) {
    calls.add('bidiStream $method');
    return outputs;
  }

  @override
  Stream<Object?> subscribe(RpcRequest request) => const Stream.empty();
}

final class _FakeOutputStreamTransport implements RpcStreamTransport {
  @override
  Stream<Object?> subscribe(RpcRequest request) => const Stream.empty();
}
