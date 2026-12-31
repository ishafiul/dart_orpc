import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:rust_http/rust_http.dart';

import '../message/rpc_http_response.dart';
import '../middleware/cors_policy.dart';
import '../rpc_http_metrics.dart';
import 'cancellation.dart';
import 'http_exchange.dart';
import 'response_compression.dart';

/// Writes responses to native exchanges, with the app's CORS headers and
/// compression.
final class ResponseWriter {
  const ResponseWriter({
    required CompiledCorsPolicy? cors,
    required bool compress,
    required RpcHttpMetricsCollector? metrics,
  }) : _cors = cors,
       _compress = compress,
       _metrics = metrics;

  final CompiledCorsPolicy? _cors;
  final bool _compress;
  final RpcHttpMetricsCollector? _metrics;

  /// Writes [response] to [exchange]. A buffered body needs no Future.
  FutureOr<void> write(HttpExchange exchange, RpcHttpResponse response) {
    final request = exchange.request;
    final cors = _cors;
    if (cors != null) response = cors.applyResponse(request, response);
    if (_compress) response = compressResponse(request, response);
    final hasBody =
        exchange.native.method != 'HEAD' &&
        response.statusCode != HttpStatus.noContent &&
        response.statusCode != HttpStatus.notModified;
    if (hasBody && response.content is RpcStreamingHttpBody) {
      // The handler has answered; what stays open is a stream.
      exchange.admitted
        ?..takeStreamSlot()
        ..leaveRequestSlot();
    }
    exchange.statusCode = response.statusCode;
    final output = exchange.native.response;
    _writeHead(output, response, requestId: request.requestId);
    if (!hasBody) return _finish(output, exchange);
    switch (response.content) {
      case RpcBufferedHttpBody(:final value):
        if (value != null) {
          final bytes = value is List<int>
              ? value
              : utf8.encode(value.toString());
          exchange.startedWriting = true;
          exchange.sentBytes += bytes.length;
          output.add(bytes);
        }
        return _finish(output, exchange);
      case RpcStreamingHttpBody(:final chunks, :final flushEachChunk):
        exchange.watchDisconnect();
        return _writeStream(output, chunks, flushEachChunk, exchange);
    }
  }

  void _writeHead(
    HttpResponse output,
    RpcHttpResponse response, {
    required String? requestId,
  }) {
    output.statusCode = response.statusCode;
    response.headers.forEach(output.headers.set);
    if (response.cookies.isNotEmpty) output.cookies.addAll(response.cookies);
    for (final entry in response.headerValues.entries) {
      for (final value in entry.value) {
        output.headers.add(entry.key, value);
      }
    }
    if (requestId != null) output.headers.set('x-request-id', requestId);
    // Events must not wait for a compressor, and a range is of the file as
    // it is.
    if (response.statusCode == HttpStatus.partialContent ||
        _isEventStream(output.headers)) {
      output.headers.set('content-encoding', 'identity');
    }
  }

  /// Ends [output]. rust_http sends a whole response without a Future.
  FutureOr<void> _finish(HttpResponse output, HttpExchange exchange) {
    exchange.finishedWriting = true;
    if (output is RustHttpResponse) {
      output.end();
      return null;
    }
    return output.close();
  }

  Future<void> _writeStream(
    HttpResponse output,
    Stream<List<int>> chunks,
    bool flushEachChunk,
    HttpExchange exchange,
  ) async {
    exchange.streaming = true;
    _metrics?.beginStream();
    final counted =
        cancellableChunks(
          chunks,
          exchange.cancellation.signal,
          onConsumerCancel: () {
            exchange.disconnected = true;
            exchange.statusCode = RpcErrorCode.cancelled.statusCode;
            exchange.request.onError?.call(
              RpcException.cancelled('HTTP consumer disconnected.'),
              StackTrace.current,
            );
            exchange.cancellation.cancel();
          },
          onStopping: exchange.admitted?.track,
        ).map((bytes) {
          exchange.startedWriting = true;
          exchange.sentBytes += bytes.length;
          return bytes;
        });
    if (flushEachChunk) {
      output.bufferOutput = false;
    }
    // IOSink owns stream cancellation on socket failure. Disabling output
    // buffering retains immediate SSE delivery without a manual write loop.
    await output.addStream(counted);
    if (exchange.disconnected) {
      // Cut the connection. An ordinary end would tell a client that only
      // closed its writing side that the body is whole.
      throw const HttpException('The client closed the connection.');
    }
    exchange.finishedWriting = true;
    await output.close();
  }
}

/// Whether [headers] declare server-sent events. Only parses the content
/// type when it can be one.
bool _isEventStream(HttpHeaders headers) {
  final contentType = headers.value(HttpHeaders.contentTypeHeader);
  return contentType != null &&
      contentType.toLowerCase().contains('text/event-stream') &&
      headers.contentType?.mimeType == 'text/event-stream';
}
