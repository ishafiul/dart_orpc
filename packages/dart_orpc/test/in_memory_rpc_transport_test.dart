import 'dart:async';

import 'package:dart_orpc/dart_orpc.dart';
import 'package:dart_orpc/testing.dart';
import 'package:test/test.dart';

ProcedureMetadata _metadata(String method) => ProcedureMetadata(
  rpcMethod: method,
  controllerNamespace: method.split('.').first,
  methodName: method.split('.').last,
  outputTypeCode: 'JsonObject',
);

final class _Missing implements Exception {
  const _Missing();
}

final class _CallerGuard implements RpcGuard {
  @override
  void canActivate(RpcGuardContext context) {
    final authorization = context.rpcContext.headerValue('authorization');
    if (authorization == null) throw RpcException.unauthorized('No token.');
  }
}

RpcUnaryProcedure<JsonObject?, Object?> _unary(
  String method,
  FutureOr<Object?> Function(RpcContext context, JsonObject? input) handler, {
  List<RpcGuard> guards = const [],
}) => RpcUnaryProcedure<JsonObject?, Object?>(
  method: method,
  metadata: _metadata(method),
  decodeInput: (input) =>
      input == null ? null : expectJsonObject(input, context: method),
  encodeOutput: (output) => output,
  guards: guards,
  handler: handler,
);

void main() {
  late List<Object> reported;
  late bool streamCancelled;
  late StreamController<int> ticks;

  RpcHttpApp app() {
    reported = [];
    streamCancelled = false;
    ticks = StreamController<int>(onCancel: () => streamCancelled = true);
    return RpcHttpApp(
      procedures: RpcProcedureRegistry([
        _unary(
          'math.double',
          (_, input) => {'value': (input!['value']! as int) * 2},
        ),
        _unary(
          'auth.me',
          (context, _) => {
            'caller': context.headerValue('authorization')?.substring(7),
            'trace': context.headerValue('x-trace'),
          },
          guards: [_CallerGuard()],
        ),
        _unary('todo.missing', (_, _) => throw const _Missing()),
        _unary('todo.broken', (_, _) => throw StateError('secret')),
        _unary('todo.raw', (_, _) => {'when': DateTime(2026)}),
        RpcStreamProcedure<Null, Object?>(
          method: 'clock.ticks',
          metadata: _metadata('clock.ticks'),
          decodeInput: (_) => null,
          encodeOutput: (tick) => {'tick': tick},
          handler: (_, _) => ticks.stream,
        ),
        RpcStreamProcedure<Null, Object?>(
          method: 'clock.doubled',
          metadata: _metadata('clock.doubled'),
          decodeInput: (_) => null,
          encodeOutput: (output) => output,
          handler: (context, _) =>
              Stream.fromFuture(context.invoke('math.double', {'value': 4})),
        ),
        RpcStreamProcedure<Null, Object?>(
          method: 'clock.served',
          metadata: _metadata('clock.served'),
          decodeInput: (_) => null,
          encodeOutput: (output) => output,
          handler: (context, _) => Stream.value({
            'methods': context.appMetadata.procedures.methods.toList(),
          }),
        ),
        RpcStreamProcedure<Null, Object?>(
          method: 'clock.missing',
          metadata: _metadata('clock.missing'),
          decodeInput: (_) => null,
          encodeOutput: (output) => output,
          handler: (_, _) => Stream.error(const _Missing()),
        ),
      ]),
      appMetadata: RpcAppMetadata(
        procedures: ProcedureMetadataRegistry([_metadata('clock.served')]),
        dtoSchemas: DtoSchemaRegistry(const []),
      ),
      serverOptions: RpcHttpServerOptions(
        mapError: (error, _) =>
            error is _Missing ? RpcException.notFound('Not found.') : null,
        onError: (event) => reported.add(event.error),
      ),
    );
  }

  Matcher throwsRpc(RpcErrorCode code) =>
      throwsA(isA<RpcException>().having((error) => error.code, 'code', code));

  group('Given a unary call', () {
    test('When it succeeds Then the result is the decoded data', () async {
      final transport = InMemoryRpcTransport(app());

      expect(
        await transport.send(
          const RpcRequest(method: 'math.double', input: {'value': 21}),
        ),
        {'value': 42},
      );
    });

    test(
      'When headers and a token are set Then guards and handlers see them',
      () async {
        final transport = InMemoryRpcTransport(
          app(),
          headers: {'X-Trace': 't1'},
          bearerTokenProvider: () => 'from-provider',
        );

        expect(await transport.send(const RpcRequest(method: 'auth.me')), {
          'caller': 'from-provider',
          'trace': 't1',
        });
        expect(
          await transport.sendWithOptions(
            const RpcRequest(method: 'auth.me'),
            options: const RpcCallOptions(bearerToken: 'per-call'),
          ),
          containsPair('caller', 'per-call'),
        );
      },
    );

    test('When a guard refuses Then the client gets its error', () {
      final transport = InMemoryRpcTransport(app());

      expect(
        transport.send(const RpcRequest(method: 'auth.me')),
        throwsRpc(RpcErrorCode.unauthorized),
      );
    });

    test(
      'When a domain error is mapped Then the client gets the mapped error',
      () async {
        final transport = InMemoryRpcTransport(app());

        await expectLater(
          transport.send(const RpcRequest(method: 'todo.missing')),
          throwsRpc(RpcErrorCode.notFound),
        );
        await expectLater(
          transport.send(const RpcRequest(method: 'todo.broken')),
          throwsRpc(RpcErrorCode.internalError),
        );
        expect(reported, [isA<_Missing>(), isA<StateError>()]);
      },
    );

    test('When the result is not JSON Then the call fails as over HTTP', () {
      final transport = InMemoryRpcTransport(app());

      expect(
        transport.send(const RpcRequest(method: 'todo.raw')),
        throwsRpc(RpcErrorCode.internalError),
      );
    });
  });

  group('Given a stream call', () {
    test('When events arrive Then the subscriber gets them as JSON', () async {
      final transport = InMemoryRpcTransport(app());
      final received = transport
          .subscribe(const RpcRequest(method: 'clock.ticks'))
          .take(2)
          .toList();
      await pumpEventQueue();

      ticks
        ..add(1)
        ..add(2);

      expect(await received, [
        {'tick': 1},
        {'tick': 2},
      ]);
      expect(streamCancelled, isTrue);
    });

    test('When the stream fails with a domain error Then it is mapped and reported', () async {
      final transport = InMemoryRpcTransport(app());

      await expectLater(
        transport.subscribe(const RpcRequest(method: 'clock.missing')).toList(),
        throwsRpc(RpcErrorCode.notFound),
      );
      expect(reported, [isA<_Missing>()]);
    });

    test(
      'When the procedure invokes another Then it runs in-process',
      () async {
        final transport = InMemoryRpcTransport(app());

        expect(
          await transport
              .subscribe(const RpcRequest(method: 'clock.doubled'))
              .toList(),
          [
            {'value': 8},
          ],
        );
      },
    );

    test(
      'When the procedure reads the app metadata Then it is bound',
      () async {
        final transport = InMemoryRpcTransport(app());

        expect(
          await transport
              .subscribe(const RpcRequest(method: 'clock.served'))
              .toList(),
          [
            {
              'methods': ['clock.served'],
            },
          ],
        );
      },
    );

    test('When the method is unknown Then the subscriber gets NOT_FOUND', () {
      final transport = InMemoryRpcTransport(app());

      expect(
        transport.subscribe(const RpcRequest(method: 'clock.none')).toList(),
        throwsRpc(RpcErrorCode.notFound),
      );
    });
  });
}
