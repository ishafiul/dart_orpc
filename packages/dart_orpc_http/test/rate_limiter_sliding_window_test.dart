import 'dart:math';

import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:test/test.dart';

void main() {
  const one = RpcHttpRequest(method: 'GET', path: '/', remoteAddress: 'one');
  const two = RpcHttpRequest(method: 'GET', path: '/', remoteAddress: 'two');
  const three = RpcHttpRequest(
    method: 'GET',
    path: '/',
    remoteAddress: 'three',
  );

  test('requests expire individually across the old window boundary', () {
    final start = DateTime.utc(2026);
    var now = start;
    final limiter = RpcHttpRateLimiter(
      const RpcHttpRateLimitOptions(
        maxRequests: 2,
        window: Duration(seconds: 10),
      ),
      clock: () => now,
    );

    expect(limiter.check(one), isNull);
    now = start.add(const Duration(seconds: 9));
    expect(limiter.check(one), isNull);
    now = start.add(const Duration(seconds: 10));
    expect(limiter.check(one), isNull);
    expect(limiter.check(one), const Duration(seconds: 9));
    now = start.add(const Duration(seconds: 19));
    expect(limiter.check(one), isNull);
    expect(limiter.check(one), const Duration(seconds: 1));
  });

  test('rejected requests do not extend expiry and preserve microseconds', () {
    final start = DateTime.utc(2026);
    var now = start;
    final limiter = RpcHttpRateLimiter(
      const RpcHttpRateLimitOptions(
        maxRequests: 1,
        window: Duration(microseconds: 10),
      ),
      clock: () => now,
    );

    expect(limiter.check(one), isNull);
    now = start.add(const Duration(microseconds: 9));
    expect(limiter.check(one), const Duration(microseconds: 1));
    expect(limiter.check(one), const Duration(microseconds: 1));
    now = start.add(const Duration(microseconds: 10));
    expect(limiter.check(one), isNull);
  });

  test('a full table evicts the identity admitted least recently', () {
    final start = DateTime.utc(2026);
    var now = start;
    final limiter = RpcHttpRateLimiter(
      const RpcHttpRateLimitOptions(
        maxRequests: 2,
        maxKeys: 2,
        window: Duration(seconds: 10),
      ),
      clock: () => now,
    );

    expect(limiter.check(one), isNull);
    now = start.add(const Duration(seconds: 1));
    expect(limiter.check(two), isNull);
    now = start.add(const Duration(seconds: 2));
    expect(limiter.check(one), isNull);
    // Full: three evicts two, admitted at 1, not one, admitted again at 2.
    expect(limiter.check(three), isNull);
    expect(limiter.check(one), const Duration(seconds: 8));
    // Two starts a fresh window, as a new identity would.
    expect(limiter.check(two), isNull);
    expect(limiter.check(two), isNull);
    expect(limiter.check(two), const Duration(seconds: 10));
  });

  test('a client with many identities cannot lock new clients out', () {
    final limiter = RpcHttpRateLimiter(
      const RpcHttpRateLimitOptions(maxRequests: 1, maxKeys: 100),
    );
    for (var index = 0; index < 1000; index++) {
      limiter.check(
        RpcHttpRequest(method: 'GET', path: '/', remoteAddress: 'a$index'),
      );
    }

    expect(limiter.check(one), isNull);
  });

  test('custom keys share limits across peer addresses and request paths', () {
    final limiter = RpcHttpRateLimiter(
      RpcHttpRateLimitOptions(
        maxRequests: 1,
        key: (request) => request.headers['x-client'] ?? 'anonymous',
      ),
      clock: () => DateTime.utc(2026),
    );

    expect(limiter.check(one), isNull);
    expect(limiter.check(two), const Duration(minutes: 1));
    expect(
      limiter.check(
        const RpcHttpRequest(
          method: 'POST',
          path: '/rpc',
          headers: {'x-client': 'other'},
        ),
      ),
      isNull,
    );
  });

  test('large timestamp queues release only the expired part of a burst', () {
    final start = DateTime.utc(2026);
    var now = start;
    final limiter = RpcHttpRateLimiter(
      const RpcHttpRateLimitOptions(
        maxRequests: 33,
        window: Duration(seconds: 10),
      ),
      clock: () => now,
    );

    for (var index = 0; index < 20; index++) {
      expect(limiter.check(one), isNull);
    }
    now = start.add(const Duration(seconds: 1));
    for (var index = 0; index < 13; index++) {
      expect(limiter.check(one), isNull);
    }
    expect(limiter.check(one), const Duration(seconds: 9));
    now = start.add(const Duration(seconds: 10));
    for (var index = 0; index < 20; index++) {
      expect(limiter.check(one), isNull);
    }
    expect(limiter.check(one), const Duration(seconds: 1));
    now = start.add(const Duration(seconds: 11));
    for (var index = 0; index < 13; index++) {
      expect(limiter.check(one), isNull);
    }
    expect(limiter.check(one), const Duration(seconds: 9));
  });

  test('backward clock changes cannot reorder identity eviction', () {
    final start = DateTime.utc(2026);
    var now = start;
    final limiter = RpcHttpRateLimiter(
      const RpcHttpRateLimitOptions(
        maxRequests: 2,
        maxKeys: 2,
        window: Duration(seconds: 10),
      ),
      clock: () => now,
    );

    expect(limiter.check(one), isNull);
    now = start.add(const Duration(seconds: 5));
    expect(limiter.check(two), isNull);
    now = start.add(const Duration(seconds: 1));
    expect(limiter.check(one), isNull);
    expect(limiter.check(one), const Duration(seconds: 5));
    now = start.add(const Duration(seconds: 9));
    // One was admitted after two, though the clock went back: two goes.
    expect(limiter.check(three), isNull);
    expect(limiter.check(one), const Duration(seconds: 1));
  });

  test(
    'admissions agree with a sliding log across sustained mixed traffic',
    () {
      var now = DateTime.utc(2026);
      final limiter = RpcHttpRateLimiter(
        const RpcHttpRateLimitOptions(
          maxRequests: 7,
          maxKeys: 3,
          window: Duration(microseconds: 100),
        ),
        clock: () => now,
      );
      final admitted = <String, List<DateTime>>{};
      final random = Random(42);
      for (var index = 0; index < 3000; index++) {
        now = now.add(Duration(microseconds: random.nextInt(12)));
        final key = '${random.nextInt(5)}';
        final cutoff = now.subtract(const Duration(microseconds: 100));
        for (final timestamps in admitted.values) {
          timestamps.removeWhere((timestamp) => !timestamp.isAfter(cutoff));
        }
        admitted.removeWhere((_, timestamps) => timestamps.isEmpty);
        final timestamps = admitted[key];
        Duration? expected;
        if (timestamps != null && timestamps.length == 7) {
          expected = timestamps.first
              .add(const Duration(microseconds: 100))
              .difference(now);
        } else {
          // A full table evicts the identity admitted least recently; an
          // admission moves its identity to the end.
          if (timestamps == null && admitted.length == 3) {
            admitted.remove(admitted.keys.first);
          }
          admitted[key] = [...?admitted.remove(key), now];
        }
        expect(
          limiter.check(
            RpcHttpRequest(method: 'GET', path: '/', remoteAddress: key),
          ),
          expected,
          reason: 'request $index for $key at $now',
        );
      }
    },
  );

  group('peerRateLimitKey', () {
    String keyOf(String? address) => peerRateLimitKey(
      RpcHttpRequest(method: 'GET', path: '/', remoteAddress: address),
    );

    test('IPv4 peers are keyed by address', () {
      expect(keyOf('192.0.2.7'), '192.0.2.7');
    });

    test('IPv6 peers in one /64 share a key', () {
      expect(keyOf('2001:db8:0:1::1'), '2001:db8:0:1::/64');
      expect(keyOf('2001:0db8:0000:0001:ffff:1:2:3'), '2001:db8:0:1::/64');
      expect(keyOf('2001:db8:0:2::1'), '2001:db8:0:2::/64');
    });

    test('IPv4-mapped IPv6 peers count as the IPv4 address', () {
      expect(keyOf('::ffff:192.0.2.7'), '192.0.2.7');
    });

    test('a missing or unparsable address keeps a key of its own', () {
      expect(keyOf(null), 'unknown');
      expect(keyOf('not:an:address'), 'not:an:address');
    });
  });

  test('one IPv6 /64 shares one limit by default', () {
    final limiter = RpcHttpRateLimiter(
      const RpcHttpRateLimitOptions(maxRequests: 1),
    );

    expect(
      limiter.check(
        const RpcHttpRequest(
          method: 'GET',
          path: '/',
          remoteAddress: '2001:db8::1',
        ),
      ),
      isNull,
    );
    expect(
      limiter.check(
        const RpcHttpRequest(
          method: 'GET',
          path: '/',
          remoteAddress: '2001:db8::2',
        ),
      ),
      isNotNull,
    );
  });

  test('invalid rate limit values are rejected', () {
    for (final options in [
      const RpcHttpRateLimitOptions(maxRequests: 0),
      const RpcHttpRateLimitOptions(maxRequests: -1),
      const RpcHttpRateLimitOptions(maxRequests: 1, window: Duration.zero),
      const RpcHttpRateLimitOptions(maxRequests: 1, maxKeys: 0),
    ]) {
      expect(() => RpcHttpRateLimiter(options), throwsArgumentError);
    }
  });
}
