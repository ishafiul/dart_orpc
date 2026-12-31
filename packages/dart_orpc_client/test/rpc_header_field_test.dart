import 'package:dart_orpc_client/dart_orpc_client.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:test/test.dart';

const _fields = [
  RpcHeaderField('x-tenant', text: '7', field: 'tenant', json: 7),
];
const _input = {'text': 'hello'};

void main() {
  group('Given a transport with per-call headers', () {
    test('When a unary call has header fields Then they are headers', () async {
      final transport = _OptionsTransport();

      await RpcCaller(transport).call<Object?>(
        method: 'search.byTenant',
        input: _input,
        options: const RpcCallOptions(headers: {'x-trace': 'a'}),
        headerFields: _fields,
        decode: (json) => json,
      );

      expect(transport.request.input, _input);
      expect(transport.options?.headers, {'x-trace': 'a', 'x-tenant': '7'});
    });

    test('When a stream has header fields Then they are headers', () async {
      final transport = _OptionsTransport();

      await RpcStreamCaller(transport)
          .call<Object?>(
            method: 'search.watch',
            input: _input,
            headerFields: _fields,
            decode: (json) => json,
          )
          .toList();

      expect(transport.request.input, _input);
      expect(transport.options?.headers, {'x-tenant': '7'});
    });
  });

  group('Given a transport without per-call headers', () {
    test('When a unary call has header fields Then they are input', () async {
      final transport = _PlainTransport();

      await RpcCaller(transport).call<Object?>(
        method: 'search.byTenant',
        input: _input,
        options: const RpcCallOptions(timeout: Duration(seconds: 5)),
        headerFields: _fields,
        decode: (json) => json,
      );

      expect(transport.request.input, {'text': 'hello', 'tenant': 7});
    });

    test('When a stream has header fields Then they are input', () async {
      final transport = _PlainTransport();

      await RpcStreamCaller(transport)
          .call<Object?>(
            method: 'search.watch',
            input: _input,
            headerFields: _fields,
            decode: (json) => json,
          )
          .toList();

      expect(transport.request.input, {'text': 'hello', 'tenant': 7});
    });

    test('When a call has its own headers Then the error names the '
        'procedure', () {
      expect(
        RpcCaller(_PlainTransport()).call<Object?>(
          method: 'search.byTenant',
          options: const RpcCallOptions(headers: {'x-trace': 'a'}),
          headerFields: _fields,
          decode: (json) => json,
        ),
        throwsA(
          isA<RpcClientConfigurationException>().having(
            (error) => error.message,
            'message',
            contains('"search.byTenant"'),
          ),
        ),
      );
    });
  });
}

base class _PlainTransport implements RpcDuplexTransport {
  late RpcRequest request;

  @override
  Future<Object?> send(RpcRequest request) async {
    this.request = request;
    return null;
  }

  @override
  Stream<Object?> subscribe(RpcRequest request) {
    this.request = request;
    return const Stream.empty();
  }
}

final class _OptionsTransport extends _PlainTransport
    implements RpcUnaryTransportWithOptions, RpcStreamTransportWithOptions {
  RpcCallOptions? options;

  @override
  Future<Object?> sendWithOptions(
    RpcRequest request, {
    RpcCallOptions? options,
  }) {
    this.options = options;
    return send(request);
  }

  @override
  Stream<Object?> subscribeWithOptions(
    RpcRequest request, {
    RpcCallOptions? options,
  }) {
    this.options = options;
    return subscribe(request);
  }
}
