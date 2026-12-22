import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dart_orpc_core/dart_orpc_core.dart';

import '../message/rpc_http_request.dart';
import '../message/rpc_http_response.dart';
import '../message/rpc_http_response_control.dart';
import 'call_pipeline.dart';

/// Answers a `POST /rpc` whose body is a JSON array of `{method, input}`
/// calls, with an array of envelopes in the same order.
///
/// Every call has its own context, so its guards, validation and errors are
/// its own: one failure does not affect the others. The calls run at the
/// same time.
final class RpcBatch {
  const RpcBatch(this._procedures, this._pipeline, {required this.maxSize});

  final RpcProcedureRegistry _procedures;
  final CallPipeline _pipeline;

  /// The most calls one batch may hold; null refuses every batch.
  final int? maxSize;

  /// Answers the calls [items] holds. A batch that is refused as a whole
  /// throws.
  Future<RpcHttpResponse> handle(
    List<Object?> items,
    RpcHttpRequest request, {
    required String path,
  }) async {
    _checkSize(items.length);
    final answers = await Future.wait([
      for (final item in items) _answer(item, request, path: path),
    ]);
    var response = RpcHttpResponse(
      statusCode: HttpStatus.ok,
      headers: const {'content-type': 'application/json; charset=utf-8'},
      body: _joinJson([for (final answer in answers) answer.json]),
    );
    for (final answer in answers) {
      response = withControlHeaders(response, answer.control);
    }
    return response;
  }

  void _checkSize(int size) {
    final maxSize = this.maxSize;
    if (maxSize == null) {
      throw RpcException.badRequest('RPC batching is not enabled.');
    }
    if (size == 0) {
      throw RpcException.badRequest('An RPC batch must hold a call.');
    }
    if (size > maxSize) {
      throw RpcException.badRequest(
        'An RPC batch may hold at most $maxSize calls.',
      );
    }
  }

  Future<_BatchAnswer> _answer(
    Object? item,
    RpcHttpRequest request, {
    required String path,
  }) async {
    try {
      final call = RpcRequest.fromJson(item);
      final context = await _pipeline.contextFor(request, path: path);
      final data = await _procedures.dispatchUnary(context, call);
      // Encoded here, so output that is not JSON fails only its own call.
      return _BatchAnswer(
        _pipeline.encodeJson(RpcSuccessResponse(data: data).toJson()),
        context.binding(rpcHttpResponseKey),
      );
    } catch (error, stack) {
      return _BatchAnswer(_failure(error, stack, request), null);
    }
  }

  /// The error envelope with the HTTP `status` the call would have had alone,
  /// which the batch's own status cannot say.
  Object _failure(Object error, StackTrace stack, RpcHttpRequest request) {
    request.onError?.call(error, stack);
    final exception = toRpcException(
      error,
      stack,
      mapError: _pipeline.mapError,
    );
    final encoding = encodeRpcError(exception);
    if (encoding.detailsError case final detailsError?) {
      request.onError?.call(detailsError, encoding.detailsStackTrace!);
    }
    return _pipeline.encodeJson({
      'status': exception.statusCode,
      ...encoding.json,
    });
  }
}

final class _BatchAnswer {
  const _BatchAnswer(this.json, this.control);

  /// The envelope, encoded.
  final Object json;
  final RpcHttpResponseControl? control;
}

/// The JSON array of [items], each already encoded as a String or as bytes.
Object _joinJson(List<Object> items) {
  if (items.every((item) => item is String)) return '[${items.join(',')}]';
  final bytes = BytesBuilder(copy: false)..addByte(0x5b);
  for (final (index, item) in items.indexed) {
    if (index > 0) bytes.addByte(0x2c);
    bytes.add(item is List<int> ? item : utf8.encode('$item'));
  }
  return (bytes..addByte(0x5d)).takeBytes();
}
