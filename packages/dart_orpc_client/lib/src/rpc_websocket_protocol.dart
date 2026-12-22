import 'dart:convert';

import 'package:dart_orpc_core/dart_orpc_core.dart';

const String rpcWebSocketSubprotocol = 'dart-orpc.v1';

enum RpcWebSocketCallKind {
  unary,
  stream,

  /// The client streams inputs with [RpcWebSocketSendFrame]s and the server
  /// answers with one [RpcWebSocketResultFrame].
  clientStream,

  /// Both sides stream: inputs in [RpcWebSocketSendFrame]s, outputs in
  /// [RpcWebSocketNextFrame]s.
  bidiStream;

  bool get hasInputStream => this == clientStream || this == bidiStream;
}

sealed class RpcWebSocketFrame {
  const RpcWebSocketFrame();

  JsonObject toJson();
}

final class RpcWebSocketCallFrame extends RpcWebSocketFrame {
  const RpcWebSocketCallFrame({
    required this.id,
    required this.kind,
    required this.method,
    this.input,
    this.resumeAfter,
  });

  final String id;
  final RpcWebSocketCallKind kind;
  final String method;
  final Object? input;

  /// For a stream call, the cursor of the last event a previous call
  /// delivered. The server resumes the stream after it.
  final String? resumeAfter;

  @override
  JsonObject toJson() => {
    'type': 'call',
    'id': id,
    'kind': kind.name,
    'method': method,
    'input': input,
    'resumeAfter': ?resumeAfter,
  };
}

/// The bearer token of the connection's later calls, in place of any it had.
///
/// A browser cannot send headers with the upgrade, so it sends its token this
/// way: in a message, which never reaches a URL or an access log. It answers
/// no call and has no reply; a call made with a refused token fails.
final class RpcWebSocketAuthFrame extends RpcWebSocketFrame {
  const RpcWebSocketAuthFrame(this.bearerToken);

  /// The token, or `null` for later calls to carry none.
  final String? bearerToken;

  @override
  JsonObject toJson() => {'type': 'auth', 'bearerToken': bearerToken};
}

/// The client's next input on a client-stream or bidirectional call. It may
/// only send as many as [RpcWebSocketPullFrame]s have granted.
final class RpcWebSocketSendFrame extends RpcWebSocketFrame {
  const RpcWebSocketSendFrame({required this.id, this.data});

  final String id;
  final Object? data;

  @override
  JsonObject toJson() => {'type': 'send', 'id': id, 'data': data};
}

/// The client has sent its last input on the call.
final class RpcWebSocketEndFrame extends RpcWebSocketFrame {
  const RpcWebSocketEndFrame(this.id);

  final String id;

  @override
  JsonObject toJson() => {'type': 'end', 'id': id};
}

/// The server grants [count] more inputs on the call: the credit that
/// bounds how far a client may send ahead of the handler.
final class RpcWebSocketPullFrame extends RpcWebSocketFrame {
  const RpcWebSocketPullFrame({required this.id, required this.count})
    : assert(count > 0);

  final String id;
  final int count;

  @override
  JsonObject toJson() => {'type': 'pull', 'id': id, 'count': count};
}

final class RpcWebSocketCancelFrame extends RpcWebSocketFrame {
  const RpcWebSocketCancelFrame(this.id);

  final String id;

  @override
  JsonObject toJson() => {'type': 'cancel', 'id': id};
}

final class RpcWebSocketResultFrame extends RpcWebSocketFrame {
  const RpcWebSocketResultFrame({required this.id, this.data});

  final String id;
  final Object? data;

  @override
  JsonObject toJson() => {'type': 'result', 'id': id, 'data': data};
}

final class RpcWebSocketNextFrame extends RpcWebSocketFrame {
  const RpcWebSocketNextFrame({required this.id, this.data, this.cursor});

  final String id;
  final Object? data;

  /// The event's position in a resumable stream, sent back as
  /// [RpcWebSocketCallFrame.resumeAfter] to continue after it.
  final String? cursor;

  @override
  JsonObject toJson() => {
    'type': 'next',
    'id': id,
    'data': data,
    'cursor': ?cursor,
  };
}

final class RpcWebSocketCompleteFrame extends RpcWebSocketFrame {
  const RpcWebSocketCompleteFrame(this.id);

  final String id;

  @override
  JsonObject toJson() => {'type': 'complete', 'id': id};
}

final class RpcWebSocketErrorFrame extends RpcWebSocketFrame {
  const RpcWebSocketErrorFrame({required this.id, required this.error});

  final String id;
  final RpcErrorBody error;

  @override
  JsonObject toJson() => {'type': 'error', 'id': id, 'error': error.toJson()};
}

final class RpcWebSocketProtocolException implements Exception {
  const RpcWebSocketProtocolException(this.message);

  final String message;

  @override
  String toString() => 'RpcWebSocketProtocolException: $message';
}

final class RpcWebSocketFrameCodec {
  const RpcWebSocketFrameCodec({this.maxFrameBytes = 1024 * 1024})
    : assert(maxFrameBytes > 0);

  final int maxFrameBytes;

  String encode(RpcWebSocketFrame frame) {
    final encoded = jsonEncode(frame.toJson());
    if (utf8.encode(encoded).length > maxFrameBytes) {
      throw const RpcWebSocketProtocolException(
        'WebSocket frame exceeds the configured size limit.',
      );
    }
    return encoded;
  }

  RpcWebSocketFrame decode(Object? message) {
    if (message is! String) {
      throw const RpcWebSocketProtocolException(
        'WebSocket frames must be UTF-8 JSON text.',
      );
    }
    if (utf8.encode(message).length > maxFrameBytes) {
      throw const RpcWebSocketProtocolException(
        'WebSocket frame exceeds the configured size limit.',
      );
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(message);
    } on FormatException {
      throw const RpcWebSocketProtocolException(
        'WebSocket frame must contain valid JSON.',
      );
    }

    final object = _object(decoded, 'WebSocket frame');
    final type = _string(object, 'type');
    return switch (type) {
      'call' => RpcWebSocketCallFrame(
        id: _id(object),
        kind: _callKind(object),
        method: _nonEmptyString(object, 'method'),
        input: object['input'],
        resumeAfter: _optionalNonEmptyString(object, 'resumeAfter'),
      ),
      'auth' => RpcWebSocketAuthFrame(_bearerToken(object)),
      'cancel' => RpcWebSocketCancelFrame(_id(object)),
      'send' => RpcWebSocketSendFrame(id: _id(object), data: object['data']),
      'end' => RpcWebSocketEndFrame(_id(object)),
      'pull' => RpcWebSocketPullFrame(id: _id(object), count: _count(object)),
      'result' => RpcWebSocketResultFrame(
        id: _id(object),
        data: object['data'],
      ),
      'next' => RpcWebSocketNextFrame(
        id: _id(object),
        data: object['data'],
        cursor: _optionalNonEmptyString(object, 'cursor'),
      ),
      'complete' => RpcWebSocketCompleteFrame(_id(object)),
      'error' => RpcWebSocketErrorFrame(
        id: _id(object),
        error: _errorBody(object),
      ),
      _ => throw RpcWebSocketProtocolException(
        'Unsupported WebSocket frame type "$type".',
      ),
    };
  }

  static RpcWebSocketCallKind _callKind(JsonObject object) {
    final value = _string(object, 'kind');
    return switch (value) {
      'unary' => RpcWebSocketCallKind.unary,
      'stream' => RpcWebSocketCallKind.stream,
      'clientStream' => RpcWebSocketCallKind.clientStream,
      'bidiStream' => RpcWebSocketCallKind.bidiStream,
      _ => throw RpcWebSocketProtocolException(
        'Unsupported RPC call kind "$value".',
      ),
    };
  }

  static RpcErrorBody _errorBody(JsonObject object) {
    final error = _object(object['error'], 'WebSocket error');
    // Details are optional context; a non-object value is ignored rather
    // than treated as a protocol error.
    final details = error['details'];
    return RpcErrorBody(
      code: _nonEmptyString(error, 'code'),
      message: _nonEmptyString(error, 'message'),
      details: details is Map ? Map<String, Object?>.from(details) : null,
    );
  }

  static final _tokenText = RegExp(r'^[\x21-\x7e]+$');

  /// Visible ASCII only, as a header would carry it.
  static String? _bearerToken(JsonObject object) {
    if (object['bearerToken'] == null) return null;
    final token = _string(object, 'bearerToken');
    if (!_tokenText.hasMatch(token)) {
      throw const RpcWebSocketProtocolException(
        'WebSocket frame "bearerToken" must be a token without spaces.',
      );
    }
    return token;
  }

  static String _id(JsonObject object) => _nonEmptyString(object, 'id');

  static int _count(JsonObject object) => switch (object['count']) {
    final int count when count > 0 => count,
    _ => throw const RpcWebSocketProtocolException(
      'WebSocket frame "count" must be a positive integer.',
    ),
  };

  static String _nonEmptyString(JsonObject object, String field) {
    final value = _string(object, field);
    if (value.trim().isEmpty) {
      throw RpcWebSocketProtocolException(
        'WebSocket frame "$field" must be non-empty.',
      );
    }
    return value;
  }

  static String? _optionalNonEmptyString(JsonObject object, String field) =>
      object[field] == null ? null : _nonEmptyString(object, field);

  static String _string(JsonObject object, String field) {
    final value = object[field];
    if (value is! String) {
      throw RpcWebSocketProtocolException(
        'WebSocket frame "$field" must be a string.',
      );
    }
    return value;
  }

  static JsonObject _object(Object? value, String context) {
    if (value is! Map) {
      throw RpcWebSocketProtocolException('$context must be an object.');
    }
    return Map<String, Object?>.from(value);
  }
}
