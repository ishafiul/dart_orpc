import 'dart:io';

import 'package:dart_orpc_core/dart_orpc_core.dart';

import 'rpc_http_response.dart';

/// Optional HTTP response control for an otherwise transport-neutral procedure.
/// Use context.binding(rpcHttpResponseKey) so WebSocket calls remain valid.
const rpcHttpResponseKey = RpcContextKey<RpcHttpResponseControl>(
  'dart_orpc.http.response',
);

final class RpcHttpResponseControl {
  int? statusCode;
  Map<String, String>? _headers;
  List<Cookie>? _cookies;

  /// Response headers to add. Created on first use.
  Map<String, String> get headers => _headers ??= {};

  /// Response cookies to add. Created on first use.
  List<Cookie> get cookies => _cookies ??= [];

  /// Whether a procedure changed nothing, so responses pass through as is.
  bool get _isUnused =>
      statusCode == null &&
      (_headers?.isEmpty ?? true) &&
      (_cookies?.isEmpty ?? true);

  RpcHttpResponse apply(RpcHttpResponse response) {
    final current = response.statusCode;
    if (_isUnused &&
        current >= 200 &&
        current <= 599 &&
        current != 204 &&
        current != 304) {
      return response;
    }
    final status = statusCode ?? response.statusCode;
    if (status < 200 || status > 599) {
      throw StateError('Invalid HTTP response status.');
    }
    final copy = response.copyWith(
      statusCode: status,
      headers: {...response.headers, ...headers},
      content: status == 204 || status == 304
          ? const RpcBufferedHttpBody(null)
          : null,
    );
    return switch (copy.content) {
      RpcBufferedHttpBody(:final value) => RpcHttpResponse(
        statusCode: copy.statusCode,
        headers: copy.headers,
        headerValues: copy.headerValues,
        cookies: [...copy.cookies, ...cookies],
        body: value,
      ),
      RpcStreamingHttpBody(:final chunks, :final flushEachChunk) =>
        RpcHttpResponse.streaming(
          statusCode: copy.statusCode,
          headers: copy.headers,
          headerValues: copy.headerValues,
          cookies: [...copy.cookies, ...cookies],
          body: chunks,
          flushEachChunk: flushEachChunk,
        ),
    };
  }
}

/// [response] with the headers and cookies [control] adds, but not its
/// status: an RPC answer keeps its envelope's status. Not exported.
RpcHttpResponse withControlHeaders(
  RpcHttpResponse response,
  RpcHttpResponseControl? control,
) => control == null || control._isUnused
    ? response
    : response.copyWith(
        headers: {...response.headers, ...control.headers},
        cookies: [...response.cookies, ...control.cookies],
      );
