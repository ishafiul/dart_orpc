import 'dart:convert';
import 'dart:typed_data';

import 'package:dart_orpc_core/dart_orpc_core.dart';

import '../routing/request_path.dart';

final class RpcHttpRequest {
  const RpcHttpRequest({
    required this.method,
    required this.path,
    this.headers = const {},
    this.queryParameters = const {},
    String body = '',
    List<int>? bodyBytes,
    this.queryParametersAll = const {},
    this.uri,
    String? remoteAddress,
    this.requestId,
    this.onError,
    this.cancellation = RpcCancellationSignal.none,
    this.bindings = const RpcContextBindings.empty(),
  }) : _body = body,
       _bodyBytes = bodyBytes,
       _remoteAddress = remoteAddress,
       _routing = null;

  RpcHttpRequest._lazyRemote({
    required this.method,
    required this.path,
    required this.headers,
    required this.queryParameters,
    required this.queryParametersAll,
    required this.uri,
    required _LazyRemoteAddress remoteAddress,
    required this.requestId,
    required this.onError,
    required this.cancellation,
  }) : bindings = const RpcContextBindings.empty(),
       _body = '',
       _bodyBytes = null,
       _remoteAddress = remoteAddress,
       _routing = null;

  RpcHttpRequest._withRouting(
    this._routing, {
    required RpcHttpRequest request,
    String? method,
    String? path,
    Map<String, String>? headers,
    Map<String, String>? queryParameters,
    Map<String, List<String>>? queryParametersAll,
    String? body,
    List<int>? bodyBytes,
    RpcContextBindings? bindings,
  }) : method = method ?? request.method,
       path = path ?? request.path,
       headers = headers ?? request.headers,
       queryParameters = queryParameters ?? request.queryParameters,
       queryParametersAll = queryParametersAll ?? request.queryParametersAll,
       _body = body ?? request._body,
       _bodyBytes = body != null ? null : bodyBytes ?? request._bodyBytes,
       uri = request.uri,
       _remoteAddress = request._remoteAddress,
       requestId = request.requestId,
       onError = request.onError,
       cancellation = request.cancellation,
       bindings = bindings ?? request.bindings;

  /// What a route registry resolved for this method and path; see
  /// [routingOf].
  final Object? _routing;

  final String method;

  /// The request path as received, still percent-encoded. To compare it with
  /// a route, use [decodedPath].
  final String path;

  /// [path] with each segment percent-decoded, as REST routes match it. A
  /// `/`, `%` or control character inside a segment stays encoded, so the
  /// segments are still the ones that were requested. Repeated slashes are
  /// one, as routes ignore them. [RpcContext.path] is this value.
  String get decodedPath => decodeRequestPath(path);
  final Map<String, String> headers;
  final Map<String, String> queryParameters;
  final String _body;
  final List<int>? _bodyBytes;

  /// UTF-8 text decoded on demand. Binary handlers can use [bodyBytes] directly.
  String get body {
    if (_bodyBytes == null) return _body;
    try {
      return utf8.decode(_bodyBytes);
    } on FormatException {
      throw RpcException.badRequest('Request body must be valid UTF-8.');
    }
  }

  List<int> get bodyBytes =>
      _bodyBytes ?? Uint8List.fromList(utf8.encode(_body)).asUnmodifiableView();

  final Map<String, List<String>> queryParametersAll;
  final Uri? uri;

  /// The peer address, resolved on first read.
  String? get remoteAddress => switch (_remoteAddress) {
    final _LazyRemoteAddress lazy => lazy.value,
    final value => value as String?,
  };

  /// A `String?`, or a [_LazyRemoteAddress] for requests read from a socket.
  final Object? _remoteAddress;
  final String? requestId;

  /// Error observer supplied by the server. Middleware should preserve it when
  /// constructing replacement requests.
  final void Function(Object error, StackTrace stackTrace)? onError;
  Map<String, String> get cookies => Map.unmodifiable({
    for (final pair in (lookupRestHeader(headers, 'cookie') ?? '').split(';'))
      if (pair.indexOf('=') case final index when index > 0)
        pair.substring(0, index).trim(): pair.substring(index + 1).trim(),
  });
  final RpcCancellationSignal cancellation;

  /// Typed values for the procedure's context, on top of the app's
  /// bindings. Middleware attaches them, for example the authenticated user:
  ///
  /// ```dart
  /// (next) => (request) => next(request.copyWith(
  ///   bindings: request.bindings.withValue(userKey, user),
  /// ))
  /// ```
  ///
  /// Guards and handlers read them with [RpcContext.binding]. A context
  /// factory's own bindings take precedence.
  final RpcContextBindings bindings;

  /// Preserve transport metadata and observers when middleware rewrites a request.
  RpcHttpRequest copyWith({
    String? method,
    String? path,
    Map<String, String>? headers,
    Map<String, String>? queryParameters,
    Map<String, List<String>>? queryParametersAll,
    String? body,
    List<int>? bodyBytes,
    RpcContextBindings? bindings,
  }) => RpcHttpRequest._withRouting(
    (method == null || method == this.method) &&
            (path == null || path == this.path)
        ? _routing
        : null,
    request: this,
    method: method,
    path: path,
    headers: headers,
    queryParameters: queryParameters,
    queryParametersAll: queryParametersAll,
    body: body,
    bodyBytes: bodyBytes,
    bindings: bindings,
  );
}

String? lookupRestHeader(Map<String, String> headers, String name) =>
    lookupRpcHeader(headers, name);

/// The routing kept with [request] by [withRouting], or null. It survives
/// copies that keep the method and path. Not exported.
Object? routingOf(RpcHttpRequest request) => request._routing;

/// [request] with [routing] kept for [routingOf]. Not exported.
RpcHttpRequest withRouting(RpcHttpRequest request, Object routing) =>
    RpcHttpRequest._withRouting(routing, request: request);

/// Whether [request] carries at least one body byte, whitespace included,
/// without the copy [RpcHttpRequest.bodyBytes] can make. Not exported.
bool hasRequestBody(RpcHttpRequest request) => switch (request._bodyBytes) {
  final bytes? => bytes.isNotEmpty,
  null => request._body.isNotEmpty,
};

final class _LazyRemoteAddress {
  _LazyRemoteAddress(this._resolve);

  final String? Function() _resolve;
  late final String? value = _resolve();
}

/// Builds the request for a native HTTP exchange. [remoteAddress] runs only
/// when something reads [RpcHttpRequest.remoteAddress]. Not exported.
RpcHttpRequest nativeRpcHttpRequest({
  required String method,
  required String path,
  required Uri uri,
  required String? Function() remoteAddress,
  required Map<String, String> headers,
  required Map<String, String> queryParameters,
  required Map<String, List<String>> queryParametersAll,
  required RpcCancellationSignal cancellation,
  String? requestId,
  void Function(Object, StackTrace)? onError,
}) => RpcHttpRequest._lazyRemote(
  method: method,
  path: path,
  uri: uri,
  remoteAddress: _LazyRemoteAddress(remoteAddress),
  headers: headers,
  queryParameters: queryParameters,
  queryParametersAll: queryParametersAll,
  requestId: requestId,
  onError: onError,
  cancellation: cancellation,
);
