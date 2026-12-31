import 'package:dart_orpc_auth/dart_orpc_auth.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:test/test.dart';

const _userKey = RpcContextKey<String>('test.user');

final class _UserGuard extends RateLimitGuard {
  _UserGuard([super.store]);

  @override
  String callerOf(RpcGuardContext context) =>
      context.rpcContext.requireBinding(_userKey);
}

/// Refuses everything, after a wait, as a shared store that is full would.
final class _RemoteStore implements RateLimitStore {
  final List<(String, int, Duration)> calls = [];

  @override
  Future<Duration?> take(
    String key, {
    required int maxCalls,
    required Duration window,
  }) async {
    calls.add((key, maxCalls, window));
    return const Duration(milliseconds: 1200);
  }
}

JsonObject _limit(Object? maxCalls, [Object? windowSeconds = 60]) => {
  'maxCalls': maxCalls,
  'windowSeconds': windowSeconds,
};

Matcher _refused(int retryAfterSeconds) => throwsA(
  isA<RpcException>()
      .having((error) => error.code, 'code', RpcErrorCode.resourceExhausted)
      .having((error) => error.details, 'details', {
        'retryAfterSeconds': retryAfterSeconds,
      }),
);

void main() {
  late DateTime now;
  late RateLimitStore store;

  setUp(() {
    now = DateTime.utc(2026);
    store = InMemoryRateLimitStore(clock: () => now);
  });

  Future<void> call(
    RpcGuard guard,
    List<JsonObject> limits, {
    String method = 'auth.login',
    String? address = '192.0.2.1',
    String user = 'ada',
  }) => runRpcGuards(
    [guard],
    rpcContext: RpcContext(
      headers: const {},
      bindings: const RpcContextBindings.empty()
          .withValue(rpcPeerKey, RpcPeer.lazy(() => address))
          .withValue(_userKey, user),
    ),
    procedure: ProcedureMetadata(
      rpcMethod: method,
      controllerNamespace: 'auth',
      methodName: 'login',
      outputTypeCode: 'void',
      customMetadata: [
        for (final limit in limits)
          ProcedureCustomMetadata(key: rateLimitMetadataKey, value: limit),
      ],
    ),
  );

  test('Given a limit When a caller uses it up Then it is refused until the window moves on', () async {
    final guard = RateLimitGuard(store);
    final limits = [_limit(2)];

    await call(guard, limits);
    now = now.add(const Duration(seconds: 20));
    await call(guard, limits);
    await expectLater(call(guard, limits), _refused(40));
    now = now.add(const Duration(seconds: 40));
    await call(guard, limits);
  });

  test('Given a limit When others call or another procedure is called Then they have counts of their own', () async {
    final guard = RateLimitGuard(store);
    final limits = [_limit(1)];

    await call(guard, limits);
    await call(guard, limits, address: '192.0.2.2');
    await call(guard, limits, method: 'auth.signUp');
    await call(guard, limits, address: '2001:db8:0:1::1');
    await expectLater(
      call(guard, limits, address: '2001:db8:0:1::2'),
      _refused(60),
    );
    await call(guard, limits, address: null);
    await expectLater(call(guard, limits, address: null), _refused(60));
  });

  test(
    'Given two limits When either is used up Then the call is refused',
    () async {
      final guard = RateLimitGuard(store);
      final limits = [_limit(1, 1), _limit(2, 3600)];

      await call(guard, limits);
      await expectLater(call(guard, limits), _refused(1));
      now = now.add(const Duration(seconds: 1));
      await call(guard, limits);
      now = now.add(const Duration(seconds: 1));
      await expectLater(call(guard, limits), _refused(3598));
    },
  );

  test('Given a guard that counts by user When users share an address Then each has its own count', () async {
    final guard = _UserGuard(store);
    final limits = [_limit(1)];

    await call(guard, limits);
    await call(guard, limits, user: 'grace');
    await expectLater(call(guard, limits, address: '192.0.2.9'), _refused(60));
  });

  test(
    'Given a store of the app When a call comes in Then it decides',
    () async {
      final remote = _RemoteStore();

      await expectLater(call(RateLimitGuard(remote), [_limit(5)]), _refused(2));

      expect(remote.calls, [
        ('auth.login:0:192.0.2.1', 5, const Duration(minutes: 1)),
      ]);
    },
  );

  test(
    'Given no limit When a procedure is called often Then it passes',
    () async {
      final guard = RateLimitGuard();
      for (var index = 0; index < 100; index++) {
        await call(guard, const []);
      }
    },
  );

  for (final limit in [
    _limit(0),
    _limit(1, -1),
    _limit('5'),
    <String, Object?>{},
  ]) {
    test('Given the malformed limit $limit When it is called Then the call '
        'fails instead of passing unlimited', () async {
      await expectLater(
        call(RateLimitGuard(), [limit]),
        throwsA(
          isA<RpcException>()
              .having((e) => e.code, 'code', RpcErrorCode.internalError)
              .having((e) => '${e.diagnostic}', 'reason', contains('maxCalls')),
        ),
      );
    });
  }
}
