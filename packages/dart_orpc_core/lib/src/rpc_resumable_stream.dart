import 'rpc_context.dart';

/// The cursor a reconnecting client resumes a stream after, bound by
/// transports that carry it outside headers, such as the WebSocket
/// transport. Read it through [RpcResumeCursor.resumeCursor].
const rpcResumeCursorKey = RpcContextKey<String>('dart_orpc.resumeCursor');

/// The resume point of a resumable server stream.
extension RpcResumeCursor on RpcContext {
  /// The cursor of the last event the client received, when it is resuming
  /// a stream declared with `@ResumableStream`; `null` on a first call.
  ///
  /// It comes from the WebSocket call or, for Server-Sent Events, from the
  /// `Last-Event-ID` header browsers send when they reconnect. Send the
  /// events after it:
  ///
  /// ```dart
  /// @ResumableStream(cursor: 'sequence')
  /// @RpcMethod()
  /// Stream<TodoEventDto> events(RpcContext context) =>
  ///     _log.after(int.tryParse(context.resumeCursor ?? '') ?? 0);
  /// ```
  ///
  /// It is client input: parse it defensively.
  String? get resumeCursor =>
      binding(rpcResumeCursorKey) ?? headerValue('last-event-id');
}

/// The cursor of [event], an encoded stream event, read from its
/// [cursorKey]: a string, or an integer as its decimal digits.
///
/// Throws a [StateError] when the event has no such cursor, or a cursor
/// with a line break or NUL, which Server-Sent Events cannot carry. The
/// generator checks the event type, so this means the event was encoded
/// by hand.
String rpcStreamCursorOf(Object? event, String cursorKey) {
  final value = event is Map<String, Object?> ? event[cursorKey] : null;
  final cursor = switch (value) {
    final String text => text,
    final int number => '$number',
    _ => throw StateError(
      'Stream event has no string or integer cursor at "$cursorKey".',
    ),
  };
  if (cursor.isEmpty || cursor.contains(_invalidCursorCharacter)) {
    throw StateError(
      'Stream event cursor at "$cursorKey" is empty or has a line break or '
      'NUL.',
    );
  }
  return cursor;
}

final _invalidCursorCharacter = RegExp('[\r\n\u0000]');
