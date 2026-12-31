import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:rust_http/rust_http.dart';

import '../message/rpc_http_request.dart';
import 'cancellation.dart';
import 'http_exchange.dart';
import 'native_header_map.dart';

/// Reads native requests, within the app's size limits and deadlines.
final class RequestReader {
  /// [bodyTimeout] bounds the whole body, [bodyIdleTimeout] the wait for
  /// each of its chunks. Null means no limit.
  const RequestReader({
    required int? maxHeadBytes,
    required int? maxBodyBytes,
    required Duration? bodyTimeout,
    required Duration? bodyIdleTimeout,
  }) : _maxHeadBytes = maxHeadBytes,
       _maxBodyBytes = maxBodyBytes,
       _bodyTimeout = bodyTimeout,
       _bodyIdleTimeout = bodyIdleTimeout;

  final int? _maxHeadBytes;
  final int? _maxBodyBytes;
  final Duration? _bodyTimeout;
  final Duration? _bodyIdleTimeout;

  /// [request] without its body.
  RpcHttpRequest readHead(
    HttpRequest request, {
    required RpcCancellationSignal cancellation,
    required String requestId,
    required void Function(Object, StackTrace) onError,
  }) {
    final uri = _wellFormed('target', () => request.uri);
    final hasQuery = uri.hasQuery;
    return nativeRpcHttpRequest(
      method: request.method,
      path: uri.path.isEmpty ? '/' : uri.path,
      uri: uri,
      remoteAddress: () => request.connectionInfo?.remoteAddress.address,
      headers: adoptRpcHeaders(
        NativeHeaderMap(request.headers),
        lowercaseNames: true,
      ),
      queryParameters: hasQuery
          ? _wellFormed('query', () => uri.queryParameters)
          : const {},
      queryParametersAll: hasQuery
          ? Map.unmodifiable(
              uri.queryParametersAll.map(
                (key, values) =>
                    MapEntry(key, List<String>.unmodifiable(values)),
              ),
            )
          : const {},
      cancellation: cancellation,
      requestId: requestId,
      onError: onError,
    );
  }

  /// The [part] of the request that [parse] reads, which the client may have
  /// sent with an escape that is not UTF-8.
  static T _wellFormed<T>(String part, T Function() parse) {
    try {
      return parse();
    } on FormatException {
      throw RpcException.badRequest('Request $part is malformed.');
    }
  }

  /// Refuses a request line and headers over the limit.
  void checkHeadSize(HttpRequest request) {
    final limit = _maxHeadBytes;
    if (limit == null) return;
    var size = utf8
        .encode('${request.method} ${request.uri} HTTP/1.1\r\n')
        .length;
    request.headers.forEach((name, values) {
      for (final value in values) {
        size += utf8.encode('$name: $value\r\n').length;
      }
    });
    if (size + 2 > limit) {
      throw const RpcException(
        code: RpcErrorCode.headersTooLarge,
        message: 'HTTP request headers exceed the maximum allowed size.',
      );
    }
  }

  /// Whether [request] can have a body. HTTP/1.1: no Content-Length and no
  /// chunked encoding means none, so most GETs skip the body stream.
  static bool hasBody(HttpRequest request) =>
      request.contentLength > 0 ||
      (request.contentLength < 0 && request.headers.chunkedTransferEncoding);

  /// Reads the body of [exchange] into its request.
  Future<void> readBody(HttpExchange exchange) async {
    exchange.watchDisconnect();
    final signal = exchange.cancellation.signal;
    final chunks = exchange.bodyChunks = StreamIterator(
      cancellableChunks(exchange.native, signal),
    );
    _checkBodySize(exchange.native.contentLength);
    final bytes = BytesBuilder(copy: false);
    final clock = Stopwatch()..start();
    try {
      while (await _nextChunk(chunks, clock)) {
        final chunk = chunks.current;
        exchange.receivedBytes += chunk.length;
        _checkBodySize(exchange.receivedBytes);
        bytes.add(chunk);
      }
    } on RustHttpBodyException catch (error) {
      throw _nativeBodyError(error);
    }
    signal.throwIfCancelled();
    exchange.bodyRead = true;
    exchange.request = exchange.request.copyWith(
      bodyBytes: bytes.takeBytes().asUnmodifiableView(),
    );
  }

  /// Waits for the next chunk, for as long as the sooner deadline allows.
  Future<bool> _nextChunk(StreamIterator<List<int>> chunks, Stopwatch clock) {
    final idle = _bodyIdleTimeout;
    final total = _bodyTimeout;
    final remaining = total == null ? null : total - clock.elapsed;
    if (remaining != null && remaining <= Duration.zero) {
      throw RpcException.requestTimeout('Request body deadline exceeded.');
    }
    final next = chunks.moveNext();
    if (remaining != null && (idle == null || remaining <= idle)) {
      return next.timeout(
        remaining,
        onTimeout: () => throw RpcException.requestTimeout(
          'Request body deadline exceeded.',
        ),
      );
    }
    return idle == null
        ? next
        : next.timeout(idle, onTimeout: () => throw _idleTimeout());
  }

  void _checkBodySize(int size) {
    final limit = _maxBodyBytes;
    if (limit != null && size > limit) {
      throw RpcException.payloadTooLarge(
        'Request body exceeds the maximum allowed size of $limit bytes.',
      );
    }
  }

  /// A body rust_http gave up on, as the error the client gets.
  RpcException _nativeBodyError(RustHttpBodyException error) =>
      switch (error.statusCode) {
        HttpStatus.requestTimeout => _idleTimeout(),
        HttpStatus.requestEntityTooLarge => RpcException.payloadTooLarge(
          _maxBodyBytes == null
              ? 'Request body exceeds the HTTP server size limit.'
              : 'Request body exceeds the maximum allowed size of '
                    '$_maxBodyBytes bytes.',
        ),
        // The uploads of one HTTP/2 connection share a buffer limit.
        HttpStatus.serviceUnavailable => RpcException.resourceExhausted(
          'Too many request bytes are in flight on this connection.',
        ),
        _ => RpcException.badRequest('Invalid request body.'),
      };

  static RpcException _idleTimeout() =>
      RpcException.requestTimeout('Request body idle timeout exceeded.');
}
