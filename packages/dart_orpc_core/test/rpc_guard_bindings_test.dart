import 'dart:async';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:test/test.dart';

const _metadata = ProcedureMetadata(
  rpcMethod: 'user.me',
  controllerNamespace: 'user',
  methodName: 'me',
  outputTypeCode: 'String',
);
const _userKey = RpcContextKey<String>('test.user');
const _roleKey = RpcContextKey<String>('test.role');

void main() {
  RpcContext context() => RpcContext(headers: const {});

  group('Given guards that bind values', () {
    test('When they run Then later guards and the result see them', () async {
      String? seenByLater;
      final guarded = await runRpcGuards(
        [
          _Guard((guard) async {
            await Future<void>.delayed(Duration.zero);
            guard.bind(_userKey, 'u1');
          }),
          _Guard((guard) {
            seenByLater = guard.rpcContext.binding(_userKey);
            guard.bind(_roleKey, 'admin');
          }),
        ],
        rpcContext: context(),
        procedure: _metadata,
      );

      expect(seenByLater, 'u1');
      expect(guarded.binding(_userKey), 'u1');
      expect(guarded.binding(_roleKey), 'admin');
    });

    test('When a guard binds a key twice Then the last value wins', () async {
      final guarded = await runRpcGuards(
        [
          _Guard((guard) {
            guard
              ..bind(_userKey, 'first')
              ..bind(_userKey, 'second');
          }),
        ],
        rpcContext: context(),
        procedure: _metadata,
      );

      expect(guarded.binding(_userKey), 'second');
    });

    test('When there are no guards Then the context is returned as is', () {
      final original = context();

      expect(
        runRpcGuards(const [], rpcContext: original, procedure: _metadata),
        completion(same(original)),
      );
    });

    test('When guards bind Then the caller context is unchanged', () async {
      final original = context();

      await runRpcGuards(
        [_Guard((guard) => guard.bind(_userKey, 'u1'))],
        rpcContext: original,
        procedure: _metadata,
      );

      expect(original.binding(_userKey), isNull);
    });
  });

  group('Given a unary procedure with a binding guard', () {
    test(
      'When invoked Then beforeInvoke and the handler see the value',
      () async {
        String? seenBefore;
        final procedure = RpcUnaryProcedure<Null, String>(
          method: 'user.me',
          metadata: _metadata,
          decodeInput: (_) => null,
          encodeOutput: (output) => output,
          guards: [_Guard((guard) => guard.bind(_userKey, 'u1'))],
          beforeInvoke: (context, _) {
            seenBefore = context.binding(_userKey);
          },
          handler: (context, _) => context.requireBinding(_userKey),
        );

        final output = await procedure.invoke(context(), null);

        expect(output, 'u1');
        expect(seenBefore, 'u1');
      },
    );
  });

  group('Given a stream procedure with a binding guard', () {
    test('When invoked Then the handler sees the value', () async {
      final procedure = RpcStreamProcedure<Null, String>(
        method: 'user.watch',
        metadata: _metadata,
        decodeInput: (_) => null,
        encodeOutput: (output) => output,
        guards: [_Guard((guard) => guard.bind(_userKey, 'u1'))],
        handler: (context, _) => Stream.value(context.requireBinding(_userKey)),
      );

      expect(await procedure.invokeStream(context(), null).toList(), ['u1']);
    });
  });
}

final class _Guard implements RpcGuard {
  _Guard(this.callback);

  final FutureOr<void> Function(RpcGuardContext) callback;

  @override
  FutureOr<void> canActivate(RpcGuardContext context) => callback(context);
}
