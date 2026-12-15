import 'dart:convert';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:http/http.dart' as http;

import 'http_rpc_interceptor.dart';
import 'rpc_client_exception.dart';
import 'rpc_call_options.dart';
import 'rpc_transport.dart';

final class HttpRpcTransport implements RpcUnaryTransportWithOptions {
  HttpRpcTransport({
    required String baseUrl,
    String endpointPath = '/rpc',
    http.Client? client,
    List<RpcInterceptorCore> interceptors = const [],
    Map<String, String> headers = const {},
    this.bearerTokenProvider,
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
          terminal: (request) => _sendHttpRequest(request, limits: limits),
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

  Future<Map<String, String>> _buildHeaders(
    RpcCallOptions? options, {
    required String contentType,
  }) async {
    final headers = <String, String>{
      'content-type': contentType,
      'accept': 'application/json',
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
      final rawRequest =
          http.AbortableRequest(
              request.method,
              request.uri,
              abortTrigger: limits?.stopped,
            )
            ..headers.addAll(request.headers);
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
        return (contentType: _jsonContentType, text: jsonEncode(json), bytes: null);
      }
      final multipart = RpcMultipart.encode(json, files);
      return (contentType: multipart.contentType, text: '', bytes: multipart.body);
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
