import 'dart:async';

import 'package:dart_orpc_core/dart_orpc_core.dart';

import '../message/rpc_http_request.dart';

/// The most open streams when only `maxConcurrentRequests` is set.
const int defaultMaxConcurrentStreams = 10000;

/// How long a stream whose client left keeps its slot while its handler does
/// not stop. A handler notices only at its next event, so one whose topic
/// stays quiet would hold the slot for good.
const Duration _abandonedStreamWait = Duration(minutes: 1);

/// The requests an app is serving, and whether it still takes new ones.
///
/// [active] requests are what a graceful shutdown waits for. The slots count
/// what still runs: a handler keeps its slot after its client left.
final class RequestTracker {
  RequestTracker({int? maxRequests, int? maxStreams})
    : _maxRequests = maxRequests,
      _maxStreams =
          maxStreams ??
          (maxRequests == null ? null : defaultMaxConcurrentStreams);

  final int? _maxRequests;
  final int? _maxStreams;
  final Set<AdmittedRequest> _active = {};

  /// Give back the slots of streams whose handler does not stop.
  final Set<Timer> _abandoned = {};
  int _requests = 0;
  int _streams = 0;
  Completer<void>? _idle;
  var _accepting = true;

  bool get isAccepting => _accepting;

  /// Admits a request, or returns null at the limit or while shutting down.
  /// [exempt] is asked at the limit whether the request is admitted anyway.
  AdmittedRequest? begin({bool Function()? exempt}) {
    if (!_accepting) return null;
    final limit = _maxRequests;
    final full = limit != null && _requests >= limit;
    if (full && !(exempt?.call() ?? false)) return null;
    final admitted = AdmittedRequest._(this, holdsRequestSlot: !full);
    if (!full) _requests++;
    _active.add(admitted);
    return admitted;
  }

  void stopAccepting() {
    _accepting = false;
    // Slots matter no more, and a timer would keep the isolate alive.
    for (final timer in _abandoned) {
      timer.cancel();
    }
    _abandoned.clear();
  }

  void _end(AdmittedRequest request) {
    _active.remove(request);
    if (_active.isEmpty) {
      _idle?.complete();
      _idle = null;
    }
  }

  /// Completes once no request is active.
  Future<void> get whenIdle {
    if (_active.isEmpty) {
      return Future<void>.value();
    }
    return (_idle ??= Completer<void>()).future;
  }

  void cancelAll() {
    for (final request in _active.toList(growable: false)) {
      request.cancellation.cancel();
    }
  }
}

/// A request [RequestTracker.begin] admitted, and the slots it holds.
final class AdmittedRequest {
  AdmittedRequest._(this._tracker, {required bool holdsRequestSlot})
    : _holdsRequestSlot = holdsRequestSlot {
    _admitted[cancellation.signal] = this;
  }

  /// By the signal, which every copy of the request keeps.
  static final Expando<AdmittedRequest> _admitted = Expando();

  final RequestTracker _tracker;
  final RpcCancellationSource cancellation = RpcCancellationSource();
  final List<Future<void>> _handlers = [];
  bool _holdsRequestSlot;
  bool _holdsStreamSlot = false;

  /// Takes a stream slot for a response or an upgraded connection that stays
  /// open, which must not use up the slots of ordinary requests. Throws when
  /// none is free. The request slot stays until [leaveRequestSlot].
  void takeStreamSlot() {
    if (_holdsStreamSlot) return;
    final limit = _tracker._maxStreams;
    if (limit != null && _tracker._streams >= limit) {
      throw RpcException.unavailable(
        'Server has reached its concurrent stream limit.',
      );
    }
    _tracker._streams++;
    _holdsStreamSlot = true;
  }

  void leaveRequestSlot() {
    if (!_holdsRequestSlot) return;
    _holdsRequestSlot = false;
    _tracker._requests--;
  }

  void _leaveStreamSlot() {
    if (!_holdsStreamSlot) return;
    _holdsStreamSlot = false;
    _tracker._streams--;
  }

  /// Keeps the slots after [end] until [handler] completes.
  void track(Future<void> handler) => _handlers.add(handler);

  /// The exchange is over. The slots are free once its handlers are, too.
  void end() {
    _tracker._end(this);
    if (_handlers.isEmpty) return _release();
    // A handler's error was reported, or is reported, by who runs it.
    final stopped = Future.wait([
      for (final handler in _handlers) handler.then((_) {}, onError: (_, _) {}),
    ]);
    Timer? timer;
    if (_holdsStreamSlot && _tracker._accepting) {
      final abandoned = _tracker._abandoned;
      timer = Timer(_abandonedStreamWait, () {
        abandoned.remove(timer);
        _release();
      });
      abandoned.add(timer);
    }
    unawaited(
      stopped.then((_) {
        timer?.cancel();
        _tracker._abandoned.remove(timer);
        _release();
      }),
    );
  }

  void _release() {
    leaveRequestSlot();
    _leaveStreamSlot();
  }
}

/// Keeps the slots of [request] until [handler] completes, when it came
/// through a server.
void trackHandler(RpcHttpRequest request, Future<void> handler) =>
    AdmittedRequest._admitted[request.cancellation]?.track(handler);
