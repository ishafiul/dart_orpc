/// An RPC error code: the [wireName] every transport sends and the HTTP
/// [statusCode] the HTTP adapter answers with.
///
/// The framework's codes are the static constants, such as [notFound]. An
/// application declares its own as constants:
///
/// ```dart
/// const cartLocked = RpcErrorCode('CART_LOCKED', 423);
/// ```
///
/// Codes are equal when their wire names are, so a code a client decodes
/// from the wire equals the server's constant. A details class annotated
/// with `@RpcError` gets its code generated instead; see `RpcErrorDetails`.
final class RpcErrorCode {
  /// An application-defined code.
  ///
  /// [wireName] is upper snake case, such as `OUT_OF_STOCK`, and must not be
  /// a built-in code's; [statusCode] is a 4xx or 5xx HTTP status. The
  /// generator checks both for the codes procedures declare; [isValidCustom]
  /// checks them at runtime.
  const RpcErrorCode(this.wireName, this.statusCode);

  static const badRequest = RpcErrorCode('BAD_REQUEST', 400);
  static const unauthorized = RpcErrorCode('UNAUTHORIZED', 401);
  static const forbidden = RpcErrorCode('FORBIDDEN', 403);
  static const notFound = RpcErrorCode('NOT_FOUND', 404);

  /// The HTTP adapter's answer to a known path asked with a method it does
  /// not accept; the response's `Allow` header lists the ones it does.
  static const methodNotAllowed = RpcErrorCode('METHOD_NOT_ALLOWED', 405);
  static const conflict = RpcErrorCode('CONFLICT', 409);
  static const requestTimeout = RpcErrorCode('REQUEST_TIMEOUT', 408);
  static const payloadTooLarge = RpcErrorCode('PAYLOAD_TOO_LARGE', 413);
  static const unsupportedMediaType = RpcErrorCode(
    'UNSUPPORTED_MEDIA_TYPE',
    415,
  );
  static const headersTooLarge = RpcErrorCode('HEADERS_TOO_LARGE', 431);
  static const cancelled = RpcErrorCode('CANCELLED', 499);
  static const resourceExhausted = RpcErrorCode('RESOURCE_EXHAUSTED', 429);
  static const unavailable = RpcErrorCode('UNAVAILABLE', 503);
  static const deadlineExceeded = RpcErrorCode('DEADLINE_EXCEEDED', 504);
  static const internalError = RpcErrorCode('INTERNAL_ERROR', 500);

  /// The framework's codes, in declaration order.
  static const List<RpcErrorCode> builtIn = [
    badRequest,
    unauthorized,
    forbidden,
    notFound,
    methodNotAllowed,
    conflict,
    requestTimeout,
    payloadTooLarge,
    unsupportedMediaType,
    headersTooLarge,
    cancelled,
    resourceExhausted,
    unavailable,
    deadlineExceeded,
    internalError,
  ];

  static final _wireNamePattern = RegExp(r'^[A-Z][A-Z0-9]*(_[A-Z0-9]+)*$');

  final String wireName;
  final int statusCode;

  /// Whether this is one of the [builtIn] codes.
  bool get isBuiltIn => tryParseWireName(wireName) != null;

  /// Whether [wireName] and [statusCode] are valid for an application code:
  /// upper snake case, not a built-in name, and a 4xx or 5xx status.
  bool get isValidCustom =>
      !isBuiltIn &&
      _wireNamePattern.hasMatch(wireName) &&
      statusCode >= 400 &&
      statusCode <= 599;

  /// The built-in code named [wireName], or `null`.
  static RpcErrorCode? tryParseWireName(String wireName) {
    for (final code in builtIn) {
      if (code.wireName == wireName) return code;
    }
    return null;
  }

  /// The code a client decodes from [wireName], or `null` when [wireName] is
  /// not a code at all.
  ///
  /// A built-in name gives the built-in code. Any other upper snake case name
  /// is an application code the server declared; it gets [statusCode], the
  /// HTTP status when the transport has one, or 500 when that is not a 4xx or
  /// 5xx status.
  static RpcErrorCode? tryFromWire(String wireName, {int statusCode = 500}) {
    final builtInCode = tryParseWireName(wireName);
    if (builtInCode != null) return builtInCode;
    if (!_wireNamePattern.hasMatch(wireName)) return null;
    final isErrorStatus = statusCode >= 400 && statusCode <= 599;
    return RpcErrorCode(wireName, isErrorStatus ? statusCode : 500);
  }

  @override
  bool operator ==(Object other) =>
      other is RpcErrorCode && other.wireName == wireName;

  @override
  int get hashCode => wireName.hashCode;

  @override
  String toString() => 'RpcErrorCode($wireName, $statusCode)';
}
