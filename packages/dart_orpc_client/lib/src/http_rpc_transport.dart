import 'dart:async';
import 'dart:convert';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:http/http.dart' as http;

import 'http_rpc_batcher.dart';
import 'http_rpc_interceptor.dart';
import 'http_rpc_stream_reconnect.dart';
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
    this.streamReconnect,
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

  /// Continues server streams after a lost connection. Null, the default,
  /// ends them with a connection error.
  final HttpStreamReconnectPolicy? streamReconnect;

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
  /// stream. With [streamReconnect], a lost connection is replaced as
  /// [HttpStreamReconnectPolicy] describes. Cancelling the subscription aborts
  /// the request. [RpcCallOptions.timeout] doesn't apply to streams.
  @override
  Stream<Object?> subscribeWithOptions(
    RpcRequest request, {
    RpcCallOptions? options,
  }) {
    final abort = Completer<void>();
    final stop = RpcCancellationSource();
    StreamSubscription<String>? lines;
    late final StreamController<Object?> controller;

    void fail(Object error, [StackTrace? stack]) {
      if (controller.isClosed) return;
      controller.addError(error, stack);
      unawaited(controller.close());
      unawaited(lines?.cancel());
      if (!abort.isCompleted) abort.complete();
    }

    void complete() {
      if (controller.isClosed) return;
      unawaited(controller.close());
      unawaited(lines?.cancel());
    }

    /// Whether any event reached the subscriber, and the last one's cursor.
    var delivered = false;
    String? cursor;

    /// Reads the stream over one connection. Completes with null when the
    /// stream is over, or with how its connection was lost.
    Future<_LostStream?> readOnce() async {
      final uri = endpointUri;
      final http.StreamedResponse response;
      try {
        response = await _openStream(
          request,
          uri,
          options,
          abortTrigger: abort.future,
          lastEventId: cursor,
        );
      } on RpcClientException catch (error, stack) {
        fail(error, stack);
        return null;
      } on http.RequestAbortedException {
        return null;
      } on Object catch (error, stack) {
        if (abort.isCompleted) return null;
        return _LostStream(
          RpcClientException(
            'Failed to open RPC stream at $uri: $error',
            kind: RpcClientErrorKind.connection,
            cause: error,
          ),
          stack,
        );
      }
      if (controller.isClosed) return null;

      final contentType = response.headers['content-type'] ?? '';
      if (response.statusCode != 200 ||
          !contentType.toLowerCase().startsWith(_eventStreamContentType)) {
        final (error, stack) = await _refusedStream(response, request, uri);
        if (_unavailableStatuses.contains(response.statusCode)) {
          return _LostStream(error, stack);
        }
        fail(error, stack);
        return null;
      }

      final lost = Completer<_LostStream?>();
      final uptime = Stopwatch()..start();
      var worked = false;
      void lose(RpcClientException error, StackTrace stack) {
        if (lost.isCompleted) return;
        worked = worked || uptime.elapsed >= _stableAfter;
        lost.complete(_LostStream(error, stack, worked: worked));
      }

      void end(void Function() close) {
        close();
        if (!lost.isCompleted) lost.complete(null);
      }

      final parser = _SseParser(
        onData: (data, id) {
          final Object? event;
          try {
            event = jsonDecode(data);
          } on FormatException catch (error, stack) {
            final invalid = _invalidResponse(
              'RPC stream from $uri sent an event that is not JSON.',
              response.statusCode,
              cause: error,
            );
            end(() => fail(invalid, stack));
            return;
          }
          if (controller.isClosed) return;
          worked = true;
          delivered = true;
          cursor = id;
          controller.add(event);
        },
        onComplete: () => end(complete),
        onError: (data) =>
            end(() => fail(_streamError(data, uri, response.statusCode))),
      );
      lines = response.stream
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(
            parser.addLine,
            onError: (Object error, StackTrace stack) {
              if (error is http.RequestAbortedException) return end(() {});
              lose(
                RpcClientException(
                  'RPC stream from $uri failed: $error',
                  kind: RpcClientErrorKind.connection,
                  cause: error,
                ),
                stack,
              );
            },
            onDone: () => lose(
              RpcClientException(
                'RPC stream from $uri ended before the server completed it.',
                kind: RpcClientErrorKind.connection,
              ),
              StackTrace.current,
            ),
            cancelOnError: true,
          );
      if (controller.isPaused) lines!.pause();
      final result = await lost.future;
      lines = null;
      return result;
    }

    Future<void> run() async {
      final policy = streamReconnect;
      var attempts = 0;
      while (true) {
        final lost = await readOnce();
        if (lost == null || controller.isClosed) return;
        if (lost.worked) attempts = 0;
        if (policy == null ||
            attempts >= policy.retry.maxAttempts ||
            (delivered && !_canResumeAfter(cursor))) {
          return fail(lost.error, lost.stack);
        }
        attempts++;
        try {
          await policy.delay.wait(
            policy.retry.backoff(attempts, random: policy.random),
            cancellation: stop.signal,
          );
        } on Object catch (error, stack) {
          if (stop.signal.isCancelled) return;
          return fail(error, stack);
        }
        if (stop.signal.isCancelled) return;
      }
    }

    controller = StreamController<Object?>(
      onListen: () => unawaited(run()),
      onPause: () => lines?.pause(),
      onResume: () => lines?.resume(),
      onCancel: () async {
        stop.cancel();
        if (!abort.isCompleted) abort.complete();
        await lines?.cancel();
      },
    );
    return controller.stream;
  }

  Duration get _stableAfter => streamReconnect?.stableAfter ?? Duration.zero;

  /// Whether a request can carry [cursor] in its `Last-Event-ID` header.
  static bool _canResumeAfter(String? cursor) =>
      cursor != null && _headerText.hasMatch(cursor);

  static final _headerText = RegExp(
    r'^[\x21-\x7e](?:[\x20-\x7e]*[\x21-\x7e])?$',
  );

  /// What a restarting server, or the proxy in front of it, answers.
  static const _unavailableStatuses = {429, 502, 503, 504};

  /// Requests the events of [request], after [lastEventId] when it resumes.
  Future<http.StreamedResponse> _openStream(
    RpcRequest request,
    Uri uri,
    RpcCallOptions? options, {
    required Future<void> abortTrigger,
    required String? lastEventId,
  }) async {
    final body = _encodeRequest(request);
    final headers = await _buildHeaders(
      options,
      contentType: body.contentType,
      accept: _eventStreamContentType,
    );
    final rawRequest =
        http.AbortableRequest('POST', uri, abortTrigger: abortTrigger)
          ..headers.addAll(
            lastEventId == null
                ? headers
                : _normalizeHeaderNames({
                    ...headers,
                    'last-event-id': lastEventId,
                  }),
          );
    if (body.bytes case final bytes?) {
      rawRequest.bodyBytes = bytes;
    } else {
      rawRequest.body = body.text;
    }
    return _client.send(rawRequest);
  }

  /// Why [response] is not a stream: the error of its envelope, or that the
  /// server answered without streaming.
  Future<(Object, StackTrace)> _refusedStream(
    http.StreamedResponse response,
    RpcRequest request,
    Uri uri,
  ) async {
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
      throw _invalidResponse(
        'RPC response from $uri was not an event stream; the server '
        'may not support streaming "${request.method}" over HTTP.',
        response.statusCode,
      );
    } on Object catch (error, stack) {
      return (error, stack);
    }
  }

  /// The error of a `dart-orpc-error` event with [data].
  static Object _streamError(String data, Uri uri, int statusCode) {
    try {
      final object = expectJsonObject(
        jsonDecode(data),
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
      return RpcException(
        code: rpcCode,
        message: expectStringField(error, 'message'),
        details: details is Map<String, Object?> ? details : null,
      );
    } on Object catch (error) {
      return _invalidResponse(
        'RPC stream from $uri sent a malformed error event.',
        statusCode,
        cause: error,
      );
    }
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

/// How a stream lost its connection.
final class _LostStream {
  const _LostStream(this.error, this.stack, {this.worked = false});

  final Object error;
  final StackTrace stack;

  /// Whether the connection delivered an event or stayed open long enough.
  final bool worked;
}

const _jsonContentType = 'application/json; charset=utf-8';
const _eventStreamContentType = 'text/event-stream';

/// Reads server-sent events line by line, as dart_orpc frames them: `data:`
/// events carry one JSON value each, with a cursor in `id:` when the stream is
/// resumable, and the named events
/// `dart-orpc-complete` and `dart-orpc-error` end the stream.
final class _SseParser {
  _SseParser({
    required this.onData,
    required this.onComplete,
    required this.onError,
  });

  final void Function(String data, String? id) onData;
  final void Function() onComplete;
  final void Function(String data) onError;

  String? _event;
  String? _id;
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
      case 'id':
        _id = value;
      case 'data':
        _data.add(value);
    }
  }

  void _dispatch() {
    final event = _event;
    final id = _id;
    final data = _data.join('\n');
    _event = null;
    _id = null;
    _data.clear();
    switch (event) {
      case 'dart-orpc-complete':
        onComplete();
      case 'dart-orpc-error':
        onError(data);
      case null || 'message':
        if (data.isNotEmpty) onData(data, id);
    }
  }
}
