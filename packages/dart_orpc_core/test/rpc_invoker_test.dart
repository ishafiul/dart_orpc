import 'dart:async';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:test/test.dart';

const _userKey = RpcContextKey<String>('test.user');

final class _DomainError implements Exception {
  const _DomainError();
}

/// Binds the `x-user` header as the caller, or refuses the call.
final class _HeaderUserGuard implements RpcGuard {
  @override
  void canActivate(RpcGuardContext context) {
    final user = context.rpcContext.headerValue('x-user');
    if (user == null) throw RpcException.unauthorized('No user.');
    context.bind(_userKey, user);
  }
}

ProcedureMetadata _metadata(
  String method, {
  RpcProcedureKind kind = RpcProcedureKind.unary,
}) => ProcedureMetadata(
  rpcMethod: method,
  controllerNamespace: method.split('.').first,
  methodName: method.split('.').last,
  kind: kind,
  outputTypeCode: 'JsonObject',
);

void main() {
  late StreamController<int> events;
  late RpcRegistryInvoker invoker;
  late RpcContext context;

  setUp(() {
    events = StreamController<int>();
    invoker = RpcRegistryInvoker(
      RpcProcedureRegistry([
        RpcUnaryProcedure<int, int>(
          method: 'math.double',
          metadata: _metadata('math.double'),
          decodeInput: (raw) =>
              raw is int ? raw : throw RpcException.badRequest('Not an int.'),
          encodeOutput: (output) => {'value': output},
          handler: (_, input) => input * 2,
        ),
        RpcUnaryProcedure<Null, String>(
          method: 'user.me',
          metadata: _metadata('user.me'),
          decodeInput: (raw) => null,
          encodeOutput: (output) => output,
          guards: [_HeaderUserGuard()],
          handler: (context, _) => context.requireBinding(_userKey),
        ),
        RpcUnaryProcedure<Null, Null>(
          method: 'fail.domain',
          metadata: _metadata('fail.domain'),
          decodeInput: (raw) => null,
          encodeOutput: (output) => output,
          handler: (_, _) => throw const _DomainError(),
        ),
        RpcUnaryProcedure<Null, Null>(
          method: 'fail.state',
          metadata: _metadata('fail.state'),
          decodeInput: (raw) => null,
          encodeOutput: (output) => output,
          handler: (_, _) => throw StateError('broken'),
        ),
        RpcStreamProcedure<Null, int>(
          method: 'math.count',
          metadata: _metadata(
            'math.count',
            kind: RpcProcedureKind.serverStream,
          ),
          decodeInput: (raw) => null,
          encodeOutput: (output) => {'n': output},
          handler: (_, _) => events.stream,
        ),
        RpcUnaryProcedure<Map<Object?, Object?>, String>(
          method: 'tenant.read',
          metadata: const ProcedureMetadata(
            rpcMethod: 'tenant.read',
            controllerNamespace: 'tenant',
            methodName: 'read',
            outputTypeCode: 'String',
            parameters: [
              ProcedureParameterMetadata(
                parameterName: 'tenant',
                wireName: 'x-tenant',
                source: ProcedureParameterSourceKind.header,
                typeCode: 'String',
              ),
            ],
          ),
          decodeInput: (raw) => (raw as Map).cast<Object?, Object?>(),
          encodeOutput: (output) => output,
          handler: (_, input) => input['tenant'] as String,
        ),
      ]),
      mapError: (error, _) => error is _DomainError
          ? RpcException.conflict('Domain conflict.')
          : null,
    );
    context = RpcContext(
      headers: const {'x-user': 'ada', 'x-tenant': 'from-client'},
      bindings: const RpcContextBindings.empty().withValue(
        rpcInvokerKey,
        invoker,
      ),
    );
  });

  group('Given an RpcRegistryInvoker', () {
    test('When a unary procedure is invoked then its encoded output is '
        'returned', () async {
      expect(await invoker.invoke(context, 'math.double', 21), {'value': 42});
    });

    test('When an explicit header-bound field is passed then the client '
        'header does not override it (GHSA-vh7r-fqhg-3j3p)', () async {
      // The context's x-tenant header is the original client's
      // ('from-client'); the calling procedure picked 'explicit'.
      expect(
        await invoker.invoke(context, 'tenant.read', {'tenant': 'explicit'}),
        'explicit',
      );
    });

    test('When a header-bound field is omitted then it is inherited from the '
        'context header', () async {
      expect(
        await invoker.invoke(context, 'tenant.read', <Object?, Object?>{}),
        'from-client',
      );
    });

    test('When the input does not decode then it fails with BAD_REQUEST', () {
      expect(
        invoker.invoke(context, 'math.double', 'x'),
        throwsA(
          isA<RpcException>().having(
            (error) => error.code,
            'code',
            RpcErrorCode.badRequest,
          ),
        ),
      );
    });

    test(
      'When the procedure has guards then they run against the context',
      () async {
        expect(await invoker.invoke(context, 'user.me'), 'ada');
        expect(
          invoker.invoke(RpcContext(headers: const {}), 'user.me'),
          throwsA(
            isA<RpcException>().having(
              (error) => error.code,
              'code',
              RpcErrorCode.unauthorized,
            ),
          ),
        );
      },
    );

    test('When the handler throws a mapped error then the mapped exception '
        'keeps the original as its diagnostic', () async {
      final error = await invoker
          .invoke(context, 'fail.domain')
          .then<Object?>((_) => null, onError: (Object error) => error);

      expect(
        error,
        isA<RpcException>()
            .having((error) => error.code, 'code', RpcErrorCode.conflict)
            .having(
              (error) => error.diagnostic,
              'diagnostic',
              isA<_DomainError>(),
            ),
      );
    });

    test('When the handler throws an unmapped error then it is an '
        'INTERNAL_ERROR carrying the original', () async {
      final error = await invoker
          .invoke(context, 'fail.state')
          .then<Object?>((_) => null, onError: (Object error) => error);

      expect(
        error,
        isA<RpcException>()
            .having((error) => error.code, 'code', RpcErrorCode.internalError)
            .having((error) => error.diagnostic, 'diagnostic', isStateError),
      );
    });

    test('When the method is unknown then it fails with NOT_FOUND', () {
      expect(
        invoker.invoke(context, 'math.missing'),
        throwsA(
          isA<RpcException>().having(
            (error) => error.code,
            'code',
            RpcErrorCode.notFound,
          ),
        ),
      );
    });

    test('When the call is cancelled then it fails with CANCELLED', () {
      final cancellation = RpcCancellationSource()..cancel();

      expect(
        invoker.invoke(
          context.copyWith(cancellation: cancellation.signal),
          'math.double',
          1,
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

    test('When a stream is invoked then encoded events arrive and cancelling '
        'stops the source', () async {
      final received = <Object?>[];
      final subscription = invoker
          .invokeStream(context, 'math.count')
          .listen(received.add);
      await pumpEventQueue();
      events
        ..add(1)
        ..add(2);
      await pumpEventQueue();
      await subscription.cancel();

      expect(received, [
        {'n': 1},
        {'n': 2},
      ]);
      expect(events.hasListener, isFalse);
    });

    test('When a stream fails with an unmapped error then the subscriber '
        'gets an RpcException', () async {
      final failure = invoker.invokeStream(context, 'math.count').first;
      await pumpEventQueue();
      events.addError(StateError('broken'));

      await expectLater(
        failure,
        throwsA(
          isA<RpcException>().having(
            (error) => error.code,
            'code',
            RpcErrorCode.internalError,
          ),
        ),
      );
    });
  });

  group('Given a context with an invoker bound', () {
    test('When it invokes then the call runs as that context', () async {
      expect(await context.invoke('user.me'), 'ada');
      expect(await context.invoke('math.double', 2), {'value': 4});
    });

    test('When it subscribes then events arrive', () async {
      final first = context.invokeStream('math.count').first;
      await pumpEventQueue();
      events.add(7);

      expect(await first, {'n': 7});
    });
  });

  test('Given a context without an invoker When it invokes then it throws a '
      'StateError explaining how to bind one', () {
    expect(
      () => RpcContext(headers: const {}).invoke('math.double', 1),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('rpcInvokerKey'),
        ),
      ),
    );
  });
}
