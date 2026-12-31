import 'dart:async';

/// Received data that waits for its listener.
///
/// While the listener is paused, or before there is one, at most about
/// [limit] bytes wait here: then `onHold(true)` asks the engine to stop
/// reading, so the client has to wait too. `onHold(false)` lets it read on
/// once half of that is taken.
final class ReceiveBuffer<T> {
  /// Creates a buffer; [sizeOf] gives the bytes of an event.
  ReceiveBuffer({required int Function(T event) sizeOf, required this._onHold})
    : _sizeOf = sizeOf {
    _controller = StreamController<T>(
      onListen: () => _hasListener = true,
      onPause: _holdWhenFull,
      onCancel: _discard,
    );
  }

  /// Bytes that may wait before the engine is asked to stop.
  static const int limit = 256 * 1024;

  /// What each event counts besides its bytes, so many tiny ones cannot
  /// fill the memory.
  static const int eventOverhead = 64;

  final int Function(T event) _sizeOf;
  final void Function(bool held) _onHold;
  late final StreamController<T> _controller;
  int _waiting = 0;
  bool _held = false;
  bool _hasListener = false;
  bool _discarding = false;

  /// The data, for one listener.
  late final Stream<T> stream = _controller.stream.map((event) {
    _waiting -= _sizeOf(event) + eventOverhead;
    if (_waiting <= limit ~/ 2) _release();
    return event;
  });

  /// Whether something listened.
  bool get hasListener => _hasListener;

  /// Whether more than [limit] bytes wait.
  bool get isFull => _waiting > limit;

  /// Whether [close] was called.
  bool get isClosed => _controller.isClosed;

  /// Adds received data.
  void add(T event) {
    if (_discarding || isClosed) return;
    _waiting += _sizeOf(event) + eventOverhead;
    _controller.add(event);
    _holdWhenFull();
  }

  /// Adds an error.
  void addError(Object error) {
    if (!_discarding && !isClosed) _controller.addError(error);
  }

  /// Ends the data. What waits still reaches the listener.
  void close() {
    _held = false; // nothing is left to read
    // Not awaited: without a listener the close future never completes.
    unawaited(_controller.close());
  }

  /// Drops what waits and what still comes. Only without a listener.
  void drop() {
    unawaited(_controller.stream.listen(null).cancel());
  }

  void _holdWhenFull() {
    if (_held || !isFull || !_controller.isPaused || isClosed) return;
    _held = true;
    _onHold(true);
  }

  void _release() {
    if (!_held) return;
    _held = false;
    _onHold(false);
  }

  void _discard() {
    _discarding = true;
    _waiting = 0;
    _release();
  }
}
