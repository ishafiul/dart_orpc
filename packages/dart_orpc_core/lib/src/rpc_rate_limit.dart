import 'dart:async';
import 'dart:collection';

/// Where rate limits count calls.
///
/// [InMemoryRateLimitStore] counts in this isolate only. Implement it over
/// Redis or a database to share quotas between workers and processes.
abstract interface class RateLimitStore {
  /// Counts a call against [key], which may make [maxCalls] in any [window].
  ///
  /// Returns null when the call is admitted, or how long until the next one
  /// can be. A refused call does not count.
  FutureOr<Duration?> take(
    String key, {
    required int maxCalls,
    required Duration window,
  });
}

/// A [RateLimitStore] in the memory of this isolate.
///
/// For each length of window it tracks up to [maxKeys] identities; see
/// [SlidingWindowLimiter].
final class InMemoryRateLimitStore implements RateLimitStore {
  InMemoryRateLimitStore({this.maxKeys = 10000, DateTime Function()? clock})
    : _clock = clock;

  final int maxKeys;
  final DateTime Function()? _clock;
  final Map<Duration, SlidingWindowLimiter> _limiters = {};

  @override
  Duration? take(
    String key, {
    required int maxCalls,
    required Duration window,
  }) => (_limiters[window] ??= SlidingWindowLimiter(
    window: window,
    maxKeys: maxKeys,
    clock: _clock,
  )).take(key, maxCalls: maxCalls);
}

/// Admits a number of calls per key in any stretch of [window].
///
/// It tracks at most [maxKeys] keys. Those whose window has passed are
/// dropped first; when it is still full, a new key evicts the one admitted
/// least recently, so filling it never locks new keys out. An evicted key
/// starts afresh.
final class SlidingWindowLimiter {
  SlidingWindowLimiter({
    required this.window,
    required this.maxKeys,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now,
       _windowMicroseconds = window.inMicroseconds {
    if (window <= Duration.zero || maxKeys <= 0) {
      throw ArgumentError('Rate limit values must be positive.');
    }
  }

  final Duration window;
  final int maxKeys;
  final DateTime Function() _clock;
  final int _windowMicroseconds;
  final Map<String, ListQueue<int>> _admitted = {};
  int? _lastCheckMicroseconds;

  /// Null means admitted; otherwise the time until a call of [key] can be.
  Duration? take(String key, {required int maxCalls}) {
    if (maxCalls <= 0) {
      throw ArgumentError('Rate limit values must be positive.');
    }
    final clockMicroseconds = _clock().microsecondsSinceEpoch;
    final previousCheck = _lastCheckMicroseconds;
    // Preserve timestamp and key expiry order across wall-clock rollbacks.
    final now = previousCheck != null && clockMicroseconds < previousCheck
        ? previousCheck
        : clockMicroseconds;
    _lastCheckMicroseconds = now;
    final cutoff = now - _windowMicroseconds;
    // Admitted keys move to the end, ordering whole-key expiry by the latest
    // timestamp. Cleanup visits expired keys without scanning active ones.
    while (_admitted.isNotEmpty && _admitted.values.first.last <= cutoff) {
      _admitted.remove(_admitted.keys.first);
    }
    final calls = _admitted[key];
    if (calls == null) {
      if (_admitted.length >= maxKeys) {
        _admitted.remove(_admitted.keys.first);
      }
      _admitted[key] = ListQueue()..addLast(now);
      return null;
    }
    while (calls.isNotEmpty && calls.first <= cutoff) {
      calls.removeFirst();
    }
    if (calls.length >= maxCalls) {
      return Duration(microseconds: calls.first + _windowMicroseconds - now);
    }
    calls.addLast(now);
    _admitted.remove(key);
    _admitted[key] = calls;
    return null;
  }
}
