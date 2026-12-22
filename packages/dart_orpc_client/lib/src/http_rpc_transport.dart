import 'dart:async';
import 'dart:convert';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:http/http.dart' as http;

import 'http_rpc_batcher.dart';
import 'http_rpc_interceptor.dart';
import 'rpc_client_exception.dart';
import 'rpc_call_options.dart';
import 'rpc_transport.dart';

/// Calls procedures over HTTP: unary calls with [send], and server streams
/// with [subscribe], read as server-sent events from the same endpoint.
///
/// Because it is both, one transport serves every unary and server-stream
/// procedure, also in browsers (where `package:http` streams with `fetch`):
///
/// ```dart
/// final transport = HttpRpcTransport(baseUrl: 'https://api.example.com');
/// final client = AppClient(
///   transports: RpcClientTransports.duplex(transport),
/// );
/// ```
///
/// [interceptors] see unary calls only; a stream's request is sent
/// directly, with the same headers and bearer token.
///
/// With [batching], unary calls started close together share one HTTP
/// request. See [RpcBatchOptions].
final class HttpRpcTransport
    implements
        RpcDuplexTransport,
        RpcUnaryTransportWithOptions,
        RpcStreamTransportWithOptions {
  HttpRpcTransport({
    required String baseUrl,
    String endpointPath = '/rpc',
    http.Client? client,
    List<RpcInterceptorCore> interceptors = const [],
    Map<String, String> headers = const {},
    this.bearerTokenProvider,
    this.batching,
  }) : _baseUri = Uri.parse(baseUrl),
       _endpointPath = _normalizeEndpointPath(endpointPath),
       _client = client ?? http.Client(),
       _interceptors = List.unmodifiable(interceptors),
       _headers = Map.unmodifiable(headers),
       _ownsClient = client == null;

  final Uri _baseUri;
  final String _endpointPath;
  final http.Client _client;
  final List<RpcInterceptorCore> _interceptors;
  final Map<String, String> _headers;
  final RpcBearerTokenProvider? bearerTokenProvider;
  final bool _ownsClient;

  /// Null, the default, sends every call on its own.
  final RpcBatchOptions? batching;

  late final HttpRpcBatcher? _batcher = switch (batching) {
    final options? => HttpRpcBatcher(options, _sendHttpRequest),
    null => null,
  };

  Uri get endpointUri => _baseUri.resolve(_endpointPath);

  @override
  Future<Object?> send(RpcRequest request) => sendWithOptions(request);

  @override
  Future<Object?> sendWithOptions(
    RpcRequest request, {
    RpcCallOptions? options,
  }) async {
    // Started before any wait, so the timeout counts the whole call.
    final limits = RpcCallLimits.of(options, method: request.method);
    try {
      final body = _encodeRequest(request);
      final httpRequest = HttpRpcRequest(
        method: 'POST',
        uri: endpointUri,
        headers: await _buildHeaders(options, contentType: body.contentType),
        body: body.text,
        bodyBytes: body.bytes,
        rpcRequest: request,
        cancellation: limits?.signal ?? RpcCancellationSignal.none,
      );

      final HttpRpcResponse response;
      try {
        final sent = _HttpRpcPipeline(
          interceptors: _interceptors,
          terminal: (request) =>
              _batcher?.send(request, limits: limits) ??
              _sendHttpRequest(request, limits: limits),
        ).send(httpRequest);
        response = await (limits == null ? sent : limits.bound(sent));
      } on RpcClientException {
        rethrow;
      } on Object catch (error) {
        // The timeout or cancellation reaches the caller as it is.
        if (identical(error, limits?.reason)) rethrow;
        throw RpcClientException(
          'Failed to send RPC request to ${httpRequest.uri}: $error',
          kind: RpcClientErrorKind.connection,
          cause: error,
        );
      }

      return _parseResponse(response);
    } finally {
      limits?.release();
    }
  }

  @override
  Stream<Object?> subscribe(RpcRequest request) =>
      subscribeWithOptions(request);

  /// Calls the server-stream procedure of [request] and emits its events.
  ///
  /// Sends the request like [send], asking for `text/event-stream`, and
  /// reads the events as they arrive. The stream ends after the server
  /// completes, or with an [RpcException] it sends, or with an
  /// [RpcClientException] when the connection fails or the response isn't a
  /// stream. Cancelling the subscription aborts the request.
  /// [RpcCallOptions.timeout] doesn't apply to streams.
  @override
  Stream<Object?> subscribeWithOptions(
    RpcRequest request, {
    RpcCallOptions? options,
  }) {
    final abort = Completer<void>();
    StreamSubscription<String>? lines;
    late final StreamController<Object?> controller;

    void fail(Object error, [StackTrace? stack]) {
      if (controller.isClosed) return;
      controller.addError(error, stack);
      unawaited(controller.close());
      unawaited(lines?.cancel());
      if (!abort.isCompleted) abort.complete();
    }

    Future<void> start() async {
      final uri = endpointUri;
      final http.StreamedResponse response;
      try {
        final body = _encodeRequest(request);
        final rawRequest =
            http.AbortableRequest('POST', uri, abortTrigger: abort.future)
              ..headers.addAll(
                await _buildHeaders(
                  options,
                  contentType: body.contentType,
                  accept: _eventStreamContentType,
                ),
              );
        if (body.bytes case final bytes?) {
          rawRequest.bodyBytes = bytes;
        } else {
          rawRequest.body = body.text;
        }
        response = await _client.send(rawRequest);
      } on RpcClientException catch (error, stack) {
        return fail(error, stack);
      } on http.RequestAbortedException {
        return;
      } on Object catch (error, stack) {
        if (abort.isCompleted) return;
        return fail(
          RpcClientException(
            'Failed to open RPC stream at $uri: $error',
            kind: RpcClientErrorKind.connection,
            cause: error,
          ),
          stack,
        );
      }
      if (controller.isClosed) return;

      final contentType = response.headers['content-type'] ?? '';
      if (response.statusCode != 200 ||
          !contentType.toLowerCase().startsWith(_eventStreamContentType)) {
        // An error envelope, or a server that answered without streaming.
        try {
          final text = await response.stream.bytesToString();
          _parseResponse(
            HttpRpcResponse(
              statusCode: response.statusCode,
              headers: response.headers,
              body: text,
              request: HttpRpcRequest(
                method: 'POST',
                uri: uri,
                headers: const {},
                body: '',
                rpcRequest: request,
              ),
            ),
          );
          fail(
            _invalidResponse(
              'RPC response from $uri was not an event stream; the server '
              'may not support streaming "${request.method}" over HTTP.',
              response.statusCode,
            ),
          );
        } on Object catch (error, stack) {
          fail(error, stack);
        }
        return;
      }

      final parser = _SseParser(
        onData: (data) {
          try {
            controller.add(jsonDecode(data));
          } on FormatException catch (error, stack) {
            fail(
              _invalidResponse(
                'RPC stream from $uri sent an event that is not JSON.',
                response.statusCode,
                cause: error,
              ),
              stack,
            );
          }
        },
        onComplete: () {
          if (controller.isClosed) return;
          unawaited(controller.close());
          unawaited(lines?.cancel());
        },
        onError: (data) {
          try {
            final decoded = jsonDecode(data);
            final object = expectJsonObject(
              decoded,
              context: 'RPC stream error from $uri',
            );
            final error = expectJsonObject(
              object['error'],
              context: 'RPC stream error from $uri',
            );
            final code = expectStringField(error, 'code', nonEmpty: true);
            final rpcCode = RpcErrorCode.tryFromWire(code);
            if (rpcCode == null) {
              throw FormatException('Malformed error code "$code".');
            }
            final details = error['details'];
            fail(
              RpcException(
                code: rpcCode,
                message: expectStringField(error, 'message'),
                details: details is Map<String, Object?> ? details : null,
              ),
            );
          } on Object catch (error, stack) {
            fail(
              _invalidResponse(
                'RPC stream from $uri sent a malformed error event.',
                response.statusCode,
                cause: error,
              ),
              stack,
            );
          }
        },
      );
      lines = response.stream
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(
            parser.addLine,
            onError: (Object error, StackTrace stack) {
              if (error is http.RequestAbortedException) return;
              fail(
                RpcClientException(
                  'RPC stream from $uri failed: $error',
                  kind: RpcClientErrorKind.connection,
                  cause: error,
                ),
                stack,
              );
            },
            onDone: () => fail(
              RpcClientException(
                'RPC stream from $uri ended before the server completed it.',
                kind: RpcClientErrorKind.connection,
              ),
            ),
            cancelOnError: true,
          );
      if (controller.isPaused) lines!.pause();
    }

    controller = StreamController<Object?>(
      onListen: () => unawaited(start()),
      onPause: () => lines?.pause(),
      onResume: () => lines?.resume(),
      onCancel: () async {
        if (!abort.isCompleted) abort.complete();
        await lines?.cancel();
      },
    );
    return controller.stream;
  }

  Future<Map<String, String>> _buildHeaders(
    RpcCallOptions? options, {
    required String contentType,
    String accept = 'application/json',
  }) async {
    final headers = <String, String>{
      'content-type': contentType,
      'accept': accept,
      ..._headers,
      if (bearerTokenProvider != null)
        ..._authorizationHeader(await bearerTokenProvider!()),
      ...?options?.headers,
    };
    final bearerToken = options?.bearerToken;
    if (bearerToken != null) {
      headers['authorization'] = _formatBearerToken(bearerToken);
    }
    // The multipart boundary is part of the content type, so no configured
    // header may replace it.
    if (RpcMultipart.matches(contentType)) {
      headers
        ..removeWhere((name, _) => name.toLowerCase() == 'content-type')
        ..['content-type'] = contentType;
    }
    return _normalizeHeaderNames(headers);
  }

  static String _formatBearerToken(String token) => 'Bearer $token';

  static Map<String, String> _authorizationHeader(String? token) {
    return token == null
        ? const {}
        : {'authorization': _formatBearerToken(token)};
  }

  static Map<String, String> _normalizeHeaderNames(
    Map<String, String> headers,
  ) {
    final normalized = <String, String>{};
    for (final entry in headers.entries) {
      String? existingKey;
      for (final key in normalized.keys) {
        if (key.toLowerCase() == entry.key.toLowerCase()) {
          existingKey = key;
          break;
        }
      }
      if (existingKey != null) {
        normalized.remove(existingKey);
      }
      normalized[entry.key] = entry.value;
    }
    return Map.unmodifiable(normalized);
  }

  /// Sends [request], aborted when [limits] stop the call.
  Future<HttpRpcResponse> _sendHttpRequest(
    HttpRpcRequest request, {
    RpcCallLimits? limits,
  }) async {
    final http.Response response;
    try {
      final rawRequest = http.AbortableRequest(
        request.method,
        request.uri,
        abortTrigger: limits?.stopped,
      )..headers.addAll(request.headers);
      if (request.bodyBytes case final bytes?) {
        rawRequest.bodyBytes = bytes;
      } else {
        rawRequest.body = request.body;
      }
      final streamedResponse = await _client.send(rawRequest);
      response = await http.Response.fromStream(streamedResponse);
    } on http.RequestAbortedException {
      throw limits!.reason!;
    } on Object catch (error) {
      throw RpcClientException(
        'Failed to send RPC request to ${request.uri}: $error',
        kind: RpcClientErrorKind.connection,
        cause: error,
      );
    }

    return HttpRpcResponse(
      statusCode: response.statusCode,
      headers: response.headers,
      body: response.body,
      request: request,
    );
  }

  void close() {
    if (_ownsClient) {
      _client.close();
    }
  }

  /// The JSON body of [request], or its multipart encoding when the input
  /// holds `RpcFile`s.
  ({String contentType, String text, List<int>? bytes}) _encodeRequest(
    RpcRequest request,
  ) {
    try {
      final (:json, :files) = extractRpcFiles(request.toJson());
      if (files == null) {
        return (
          contentType: _jsonContentType,
          text: jsonEncode(json),
          bytes: null,
        );
      }
      final multipart = RpcMultipart.encode(json, files);
      return (
        contentType: multipart.contentType,
        text: '',
        bytes: multipart.body,
      );
    } on Object catch (error) {
      throw RpcClientException(
        'Failed to encode RPC request for "${request.method}": $error',
        kind: RpcClientErrorKind.encoding,
        cause: error,
      );
    }
  }

  Object? _parseResponse(HttpRpcResponse response) {
    final responseUri = response.request.uri;
    final status = response.statusCode;
    if (response.body.isEmpty) {
      throw _invalidResponse(
        'RPC response from $responseUri was empty.',
        status,
      );
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException catch (error) {
      throw _invalidResponse(
        'RPC response from $responseUri was not valid JSON.',
        status,
        cause: error,
      );
    }

    final object = _expectClientJsonObject(
      value: decoded,
      context: 'RPC response from $responseUri',
      statusCode: status,
    );
    if (object.containsKey('error')) {
      final error = _expectClientJsonObject(
        value: object['error'],
        context: 'RPC error response from $responseUri',
        statusCode: status,
      );
      final code = _expectClientStringField(error, 'code', status);
      final message = _expectClientStringField(error, 'message', status);
      final parsedCode = RpcErrorCode.tryFromWire(code, statusCode: status);

      if (parsedCode == null) {
        throw _invalidResponse(
          'RPC response from $responseUri returned malformed error code "$code".',
          status,
        );
      }

      // Details are optional context; a non-object value is ignored rather
      // than hiding the server's error.
      final details = error['details'];
      throw RpcException(
        code: parsedCode,
        message: message,
        details: details is Map<String, Object?> ? details : null,
      );
    }

    if (response.statusCode >= 400) {
      throw _invalidResponse(
        'RPC response from $responseUri returned HTTP $status without an RPC error envelope.',
        status,
      );
    }

    if (!object.containsKey('data')) {
      throw _invalidResponse(
        'RPC response from $responseUri must contain a "data" field.',
        status,
      );
    }

    return object['data'];
  }

  static String _normalizeEndpointPath(String endpointPath) {
    if (endpointPath.isEmpty) {
      return '/rpc';
    }

    return endpointPath.startsWith('/') ? endpointPath : '/$endpointPath';
  }

  static RpcClientException _invalidResponse(
    String message,
    int statusCode, {
    Object? cause,
  }) => RpcClientException(
    message,
    kind: RpcClientErrorKind.invalidResponse,
    statusCode: statusCode,
    cause: cause,
  );

  static JsonObject _expectClientJsonObject({
    required Object? value,
    required String context,
    required int statusCode,
  }) {
    try {
      return expectJsonObject(value, context: context);
    } on RpcException catch (error) {
      throw _invalidResponse(error.message, statusCode);
    }
  }

  static String _expectClientStringField(
    JsonObject json,
    String field,
    int statusCode,
  ) {
    try {
      return expectStringField(json, field, nonEmpty: true);
    } on RpcException catch (error) {
      throw _invalidResponse(error.message, statusCode);
    }
  }
}

typedef _HttpRpcTerminal = Future<HttpRpcResponse> Function(
  HttpRpcRequest request,
);

final class _HttpRpcPipeline {
  const _HttpRpcPipeline({required this.interceptors, required this.terminal});

  final List<RpcInterceptorCore> interceptors;
  final _HttpRpcTerminal terminal;

  Future<HttpRpcResponse> send(HttpRpcRequest request) {
    return _HttpRpcPipelineHandler(
      interceptors: interceptors,
      terminal: terminal,
      index: 0,
    ).next(request);
  }
}

final class _HttpRpcPipelineHandler implements HttpRpcHandler {
  const _HttpRpcPipelineHandler({
    required this.interceptors,
    required this.terminal,
    required this.index,
  });

  final List<RpcInterceptorCore> interceptors;
  final _HttpRpcTerminal terminal;
  final int index;

  @override
  Future<HttpRpcResponse> next(HttpRpcRequest request) {
    if (index == interceptors.length) {
      return terminal(request);
    }

    return interceptors[index].intercept(
      request,
      _HttpRpcPipelineHandler(
        interceptors: interceptors,
        terminal: terminal,
        index: index + 1,
      ),
    );
  }
}

const _jsonContentType = 'application/json; charset=utf-8';
const _eventStreamContentType = 'text/event-stream';

/// Reads server-sent events line by line, as dart_orpc frames them: `data:`
/// events carry one JSON value each, and the named events
/// `dart-orpc-complete` and `dart-orpc-error` end the stream.
final class _SseParser {
  _SseParser({
    required this.onData,
    required this.onComplete,
    required this.onError,
  });

  final void Function(String data) onData;
  final void Function() onComplete;
  final void Function(String data) onError;

  String? _event;
  final _data = <String>[];

  void addLine(String line) {
    if (line.isEmpty) {
      _dispatch();
      return;
    }
    if (line.startsWith(':')) return; // A comment, such as a heartbeat.
    final colon = line.indexOf(':');
    final field = colon < 0 ? line : line.substring(0, colon);
    var value = colon < 0 ? '' : line.substring(colon + 1);
    if (value.startsWith(' ')) value = value.substring(1);
    switch (field) {
      case 'event':
        _event = value;
      case 'data':
        _data.add(value);
    }
  }

  void _dispatch() {
    final event = _event;
    final data = _data.join('\n');
    _event = null;
    _data.clear();
    switch (event) {
      case 'dart-orpc-complete':
        onComplete();
      case 'dart-orpc-error':
        onError(data);
      case null || 'message':
        if (data.isNotEmpty) onData(data);
    }
  }
}
