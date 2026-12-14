import 'dart:convert';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:test/test.dart';

const _userKey = RpcContextKey<String>('test.user');

final class _DomainError implements Exception {
  const _DomainError();
}

/// Binds the `authorization` header as the caller unless one is bound.
final class _AuthGuard implements RpcGuard {
  @override
  void canActivate(RpcGuardContext context) {
    if (context.rpcContext.binding(_userKey) != null) return;
    final user = context.rpcContext.headerValue('authorization');
    if (user == null) throw RpcException.unauthorized('Sign in first.');
    context.bind(_userKey, user);
  }
}

ProcedureMetadata _metadata(String method) => ProcedureMetadata(
  rpcMethod: method,
  controllerNamespace: method.split('.').first,
  methodName: method.split('.').last,
  outputTypeCode: 'JsonObject',
);

RpcProcedureRegistry _procedures() => RpcProcedureRegistry([
  RpcUnaryProcedure<Object?, Object?>(
    method: 'tool.whoami',
    metadata: _metadata('tool.whoami'),
    decodeInput: (raw) => raw,
    encodeOutput: (output) => output,
    guards: [_AuthGuard()],
    handler: (context, _) {
      context.binding(rpcHttpResponseKey)?.headers['x-tool'] = 'leaked';
      return {'user': context.requireBinding(_userKey)};
    },
  ),
  RpcUnaryProcedure<Object?, Object?>(
    method: 'tool.fail',
    metadata: _metadata('tool.fail'),
    decodeInput: (raw) => raw,
    encodeOutput: (output) => output,
    handler: (_, _) => throw const _DomainError(),
  ),
  RpcStreamProcedure<Object?, int>(
    method: 'tool.count',
    metadata: _metadata('tool.count'),
    decodeInput: (raw) => raw,
    encodeOutput: (output) => output,
    guards: [_AuthGuard()],
    handler: (_, _) => Stream.fromIterable([1, 2, 3]),
  ),
  RpcUnaryProcedure<Object?, Object?>(
    method: 'chat.ask',
    metadata: _metadata('chat.ask'),
    decodeInput: (raw) => raw,
    encodeOutput: (output) => output,
    handler: (context, _) async {
      final tool = await context.invoke('tool.whoami');
      final events = await context.invokeStream('tool.count').toList();
      try {
        await context.invoke('tool.fail');
      } on RpcException catch (error) {
        return {'tool': tool, 'events': events, 'error': error.code.wireName};
      }
      return {'tool': tool, 'events': events};
    },
  ),
]);

RpcException? _mapError(Object error, StackTrace _) =>
    error is _DomainError ? RpcException.conflict('Domain conflict.') : null;

void main() {
  group('Given an RpcHttpApp', () {
    late RpcHttpApp app;

    setUp(() {
      app = RpcHttpApp(
        procedures: _procedures(),
        serverOptions: const RpcHttpServerOptions(mapError: _mapError),
      );
    });

    tearDown(() => app.close());

    test('When a handler invokes procedures then they run as its caller and '
        'errors map as for remote calls', () async {
      final response = await app.handler(
        RpcHttpRequest(
          method: 'POST',
          path: '/rpc/chat.ask',
          headers: const {'authorization': 'ada'},
          body: '',
        ),
      );

      expect(jsonDecode(utf8.decode(response.body! as List<int>)), {
        'data': {
          'tool': {'user': 'ada'},
          'events': [1, 2, 3],
          'error': 'CONFLICT',
        },
      });
    });

    test('When an invoked procedure sets response headers then the calling '
        'response does not get them', () async {
      final response = await app.handler(
        RpcHttpRequest(
          method: 'POST',
          path: '/rpc/chat.ask',
          headers: const {'authorization': 'ada'},
          body: '',
        ),
      );

      expect(response.headers, isNot(contains('x-tool')));
    });

    test(
      'When invoked with headers then guards authenticate from them',
      () async {
        expect(
          await app.invoke(
            'tool.whoami',
            headers: const {'authorization': 'bo'},
          ),
          {'user': 'bo'},
        );
      },
    );

    test('When invoked with a bound caller then guards see it', () async {
      expect(
        await app.invoke(
          'tool.whoami',
          bindings: const RpcContextBindings.empty().withValue(_userKey, 'cy'),
        ),
        {'user': 'cy'},
      );
    });

    test('When invoked without a caller then the guard refuses it', () {
      expect(
        app.invoke('tool.whoami'),
        throwsA(
          isA<RpcException>().having(
            (error) => error.code,
            'code',
            RpcErrorCode.unauthorized,
          ),
        ),
      );
    });

    test('When the procedure throws a domain error then mapError applies', () {
      expect(
        app.invoke('tool.fail'),
        throwsA(
          isA<RpcException>().having(
            (error) => error.code,
            'code',
            RpcErrorCode.conflict,
          ),
        ),
      );
    });

    test('When the call is already cancelled then it fails with CANCELLED', () {
      expect(
        app.invoke(
          'tool.whoami',
          headers: const {'authorization': 'ada'},
          cancellation: (RpcCancellationSource()..cancel()).signal,
        ),
        throwsA(
          isA<RpcException>().having(
            (error) => error.code,
            'code',
            RpcErrorCode.cancelled,
          ),
        ),
      );
    });

    test('When a stream is invoked then its events arrive', () async {
      expect(
        await app
            .invokeStream('tool.count', headers: const {'authorization': 'a'})
            .toList(),
        [1, 2, 3],
      );
    });
  });

  test('Given a handler built without an app When a procedure invokes '
      'another then it works', () async {
    final handler = createRpcHttpHandler(
      procedures: _procedures(),
      mapError: _mapError,
    );

    final response = await handler(
      RpcHttpRequest(
        method: 'POST',
        path: '/rpc/chat.ask',
        headers: const {'authorization': 'dee'},
        body: '',
      ),
    );

    expect(
      (jsonDecode(response.body as String) as Map)['data'],
      containsPair('tool', {'user': 'dee'}),
    );
  });
}
