import 'dart:async';
import 'dart:convert';

import 'package:dart_orpc_core/dart_orpc_core.dart';

import 'http_rpc_interceptor.dart';
import 'rpc_call_options.dart';
import 'rpc_client_exception.dart';

/// Turns on batching in an `HttpRpcTransport`: unary calls started close
/// together share one `POST /rpc`.
///
/// The server must accept batches of [maxSize] calls
/// (`RpcHttpServerOptions.maxRpcBatchSize`); it refuses larger ones.
final class RpcBatchOptions {
  const RpcBatchOptions({this.maxSize = 20, this.window = Duration.zero})
    : assert(maxSize > 0, 'maxSize must be positive');

  /// The most calls one request carries. A full batch is sent at once.
  final int maxSize;

  /// How long the first call of a batch waits for others. Zero gathers the
  /// calls started in the same turn of the event loop.
  final Duration window;
}

/// Sends [request] on its own, aborted when [limits] stop it.
typedef HttpRpcSend = Future<HttpRpcResponse> Function(
  HttpRpcRequest request, {
  RpcCallLimits? limits,
});

/// Gathers calls into batches. Not exported.
///
/// It sits below the interceptors, which see one request and one response
/// per call. Only calls with the same URI and headers share a batch, because
/// the headers of a batch apply to all its calls.
final class HttpRpcBatcher {
  HttpRpcBatcher(this._options, this._send);

  final RpcBatchOptions _options;
  final HttpRpcSend _send;
  final List<_Batch> _open = [];

  Future<HttpRpcResponse> send(
    HttpRpcRequest request, {
    RpcCallLimits? limits,
  }) {
    // Files need a multipart body of their own.
    if (request.method != 'POST' || request.bodyBytes != null) {
      return _send(request, limits: limits);
    }
    final headers = {
      for (final MapEntry(:key, :value) in request.headers.entries)
        key.toLowerCase(): value,
    };
    final batch = _open.firstWhere(
      (batch) => batch.takes(request.uri, headers),
      orElse: () => _openBatch(request.uri, headers),
    );
    final call = _BatchedCall(request, limits);
    batch.calls.add(call);
    if (batch.calls.length >= _options.maxSize) _flush(batch);
    return call.response.future;
  }

  _Batch _openBatch(Uri uri, Map<String, String> headers) {
    final batch = _Batch(uri, headers);
    batch.timer = Timer(_options.window, () => _flush(batch));
    _open.add(batch);
    return batch;
  }

  void _flush(_Batch batch) {
    batch.timer?.cancel();
    _open.remove(batch);
    final calls = <_BatchedCall>[];
    for (final call in batch.calls) {
      if (call.limits?.reason case final reason?) {
        call.response.completeError(reason);
      } else {
        calls.add(call);
      }
    }
    if (calls.isEmpty) return;
    if (calls case [final only]) {
      only.response.complete(_send(only.request, limits: only.limits));
      return;
    }
    unawaited(_sendBatch(calls));
  }

  Future<void> _sendBatch(List<_BatchedCall> calls) async {
    final limits = _abortWhenAllStopped(calls);
    try {
      final first = calls.first.request;
      final response = await _send(
        HttpRpcRequest(
          method: first.method,
          uri: first.uri,
          headers: first.headers,
          body: '[${calls.map((call) => call.request.body).join(',')}]',
          rpcRequest: first.rpcRequest,
        ),
        limits: limits,
      );
      final answers = _split(response, calls);
      for (final (index, call) in calls.indexed) {
        call.response.complete(answers[index]);
      }
    } on Object catch (error, stack) {
      for (final call in calls) {
        call.response.completeError(error, stack);
      }
    } finally {
      limits?.release();
    }
  }

  /// Limits that stop once every call of [calls] has stopped, or null when
  /// one of them has no limits and so keeps the request going.
  static RpcCallLimits? _abortWhenAllStopped(List<_BatchedCall> calls) {
    final all = <RpcCallLimits>[];
    for (final call in calls) {
      final limits = call.limits;
      if (limits == null) return null;
      all.add(limits);
    }
    final source = RpcCancellationSource();
    var running = all.length;
    for (final limits in all) {
      limits.stopped.then((_) {
        if (--running == 0) source.cancel();
      });
    }
    return RpcCallLimits.of(
      RpcCallOptions(cancellation: source.signal),
      method: calls.first.request.rpcRequest.method,
    );
  }

  /// One response per call. When the server answered the request as a whole,
  /// such as with `429`, that is the answer to every call.
  static List<HttpRpcResponse> _split(
    HttpRpcResponse response,
    List<_BatchedCall> calls,
  ) {
    final Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      return [for (final call in calls) _answer(response, call)];
    }
    if (decoded is! List<Object?>) {
      return [for (final call in calls) _answer(response, call)];
    }
    if (decoded.length != calls.length) {
      throw RpcClientException(
        'RPC batch response from ${response.request.uri} holds '
        '${decoded.length} answers to ${calls.length} calls.',
        kind: RpcClientErrorKind.invalidResponse,
        statusCode: response.statusCode,
      );
    }
    return [
      for (final (index, call) in calls.indexed)
        _answer(
          response,
          call,
          statusCode: switch (decoded[index]) {
            {'status': final int status} => status,
            _ => null,
          },
          body: jsonEncode(decoded[index]),
        ),
    ];
  }

  static HttpRpcResponse _answer(
    HttpRpcResponse response,
    _BatchedCall call, {
    int? statusCode,
    String? body,
  }) => HttpRpcResponse(
    statusCode: statusCode ?? response.statusCode,
    headers: response.headers,
    body: body ?? response.body,
    request: call.request,
  );
}

final class _Batch {
  _Batch(this.uri, this.headers);

  final Uri uri;
  final Map<String, String> headers;
  final List<_BatchedCall> calls = [];
  Timer? timer;

  bool takes(Uri uri, Map<String, String> headers) =>
      uri == this.uri &&
      headers.length == this.headers.length &&
      headers.entries.every((entry) => this.headers[entry.key] == entry.value);
}

final class _BatchedCall {
  _BatchedCall(this.request, this.limits);

  final HttpRpcRequest request;
  final RpcCallLimits? limits;
  final Completer<HttpRpcResponse> response = Completer();
}
