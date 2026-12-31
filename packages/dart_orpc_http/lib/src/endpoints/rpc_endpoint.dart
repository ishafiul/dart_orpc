import 'dart:convert';
import 'dart:io';

import 'package:dart_orpc_core/dart_orpc_core.dart';

import '../media_type.dart';
import '../message/json_response.dart';
import '../message/request_body.dart';
import '../message/rpc_http_request.dart';
import '../message/rpc_http_response.dart';
import '../message/rpc_http_response_control.dart';
import '../routing/request_path.dart';
import '../rpc_observer.dart';
import 'call_pipeline.dart';
import 'rpc_batch.dart';

const _rpcPath = '/rpc';

/// The paths under `/rpc` that each name one procedure: `/rpc/{method}`.
const _rpcMethodPathPrefix = '/rpc/';

/// Whether [path] is `/rpc` or under it, which REST routes may not use.
bool isReservedRpcPath(String path) => isRpcPath(normalizePath(path));

/// Whether the normalized [path] is one [RpcEndpoint] answers.
bool isRpcPath(String path) =>
    path == _rpcPath || path.startsWith(_rpcMethodPathPrefix);

/// Answers RPC calls: `POST /rpc` with a `{method, input}` envelope, or
/// `POST /rpc/{method}` with the input itself as the body (none when the
/// body is empty). Both answer with the same envelope.
///
/// With [maxBatchSize], the body of `POST /rpc` may also be an array of
/// envelopes. See [RpcBatch].
///
/// A server-stream procedure called with `accept: text/event-stream` streams
/// its events as server-sent events instead, framed like a
/// `RestMapping.sse` route: one `data:` line per event, then
/// `event: dart-orpc-complete` or `event: dart-orpc-error`. This is what
/// `HttpRpcTransport.subscribe` reads.
final class RpcEndpoint {
  RpcEndpoint(this._procedures, this._pipeline, {int? maxBatchSize})
    : _batch = RpcBatch(_procedures, _pipeline, maxSize: maxBatchSize);

  final RpcProcedureRegistry _procedures;
  final CallPipeline _pipeline;
  final RpcBatch _batch;

  /// Answers [request], whose normalized path is [path].
  Future<RpcHttpResponse> handle(
    RpcHttpRequest request, {
    required String path,
  }) async {
    if (request.method != 'POST') {
      return methodNotAllowedResponse(
        'RPC endpoint only accepts POST requests.',
        allow: 'POST',
      );
    }

    try {
      final contentType = _checkContentType(request);
      final RpcRequest call;
      if (path == _rpcPath) {
        final envelope = _decodeBody(request, contentType);
        if (envelope is List<Object?> && !isMultipartMediaType(contentType)) {
          return await _batch.handle(envelope, request, path: path);
        }
        call = RpcRequest.fromJson(envelope);
      } else {
        call = _readPathCall(request, path, contentType);
      }
      currentRpcCallObservation()?.identify(call.method);
      if (isMultipartMediaType(contentType)) _checkTakesFiles(call.method);
      final built = _pipeline.contextFor(request, path: path);
      final context = built is Future<RpcContext> ? await built : built;
      final response =
          _acceptsEventStream(request) &&
              _procedures.kindOf(call.method) == RpcProcedureKind.serverStream
          ? _pipeline.eventStream(
              _procedures.dispatchStream(context, call),
              request: request,
              context: context,
              cursorKey: _procedures.metadataOf(call.method)?.resumeCursorKey,
            )
          : jsonResponse(
              HttpStatus.ok,
              RpcSuccessResponse(
                data: await _procedures.dispatchUnary(context, call),
              ).toJson(),
              encodeJson: _pipeline.encodeJson,
            );
      return withControlHeaders(response, context.binding(rpcHttpResponseKey));
    } on _InvalidRpcJsonBody {
      return requestErrorResponse(
        RpcException.badRequest('RPC request body must be valid JSON.'),
        request,
      );
    } catch (error, stack) {
      return _pipeline.failure(error, stack, request);
    }
  }

  /// The content type of [request], once it is one a call takes.
  String? _checkContentType(RpcHttpRequest request) {
    final contentType = lookupRestHeader(request.headers, 'content-type');
    // A body needs a type: a cross-site `fetch` of an untyped Blob sends
    // none, without a CORS preflight.
    if (contentType == null
        ? hasRequestBody(request)
        : !isMultipartMediaType(contentType) && !isJsonMediaType(contentType)) {
      throw const RpcException(
        code: RpcErrorCode.unsupportedMediaType,
        message:
            'RPC requests require a JSON or multipart/form-data content type.',
      );
    }
    return contentType;
  }

  Object? _decodeBody(RpcHttpRequest request, String? contentType) =>
      contentType != null && isMultipartMediaType(contentType)
      ? decodeMultipartBody(request, contentType)
      : _decodeJsonBody(request);

  /// The call to `/rpc/{method}`, whose body is the input itself.
  RpcRequest _readPathCall(
    RpcHttpRequest request,
    String path,
    String? contentType,
  ) => RpcRequest(
    method: _methodFromPath(path),
    input: !isMultipartMediaType(contentType) && isBlankJson(request.bodyBytes)
        ? null
        : _decodeBody(request, contentType),
  );

  /// Refuses a multipart call to a procedure whose input holds no files.
  void _checkTakesFiles(String method) {
    final multipartInputs = _pipeline.multipartInputs;
    if (!multipartInputs.knowsSchemas) return;
    final metadata = _procedures.metadataOf(method);
    if (metadata != null && !multipartInputs.accepts(metadata)) {
      throw RpcException(
        code: RpcErrorCode.unsupportedMediaType,
        message:
            'RPC method "$method" takes a JSON body: '
            'multipart/form-data is accepted only for inputs with files.',
      );
    }
  }
}

/// Whether [request] asks for `text/event-stream`.
bool _acceptsEventStream(RpcHttpRequest request) {
  final accept = lookupRestHeader(request.headers, 'accept');
  if (accept == null) return false;
  return accept
      .split(',')
      .any(
        (type) =>
            type.split(';').first.trim().toLowerCase() == 'text/event-stream',
      );
}

/// The request body as JSON. For invalid UTF-8 or JSON, reports the
/// [FormatException], which says where parsing failed, and throws
/// [_InvalidRpcJsonBody].
Object? _decodeJsonBody(RpcHttpRequest request) {
  if (isJsonNestedTooDeep(request.bodyBytes)) {
    throw RpcException.badRequest(jsonNestedTooDeepMessage);
  }
  try {
    return utf8Json.convert(request.bodyBytes);
  } on FormatException {
    // Slow path for the exact error: invalid UTF-8 or invalid JSON.
    try {
      return jsonDecode(request.body);
    } on FormatException catch (error, stack) {
      request.onError?.call(error, stack);
      throw const _InvalidRpcJsonBody();
    }
  }
}

/// An RPC body that is not JSON, already reported.
final class _InvalidRpcJsonBody implements Exception {
  const _InvalidRpcJsonBody();
}

/// The procedure `/rpc/{method}` names, percent-decoded.
String _methodFromPath(String path) =>
    decodePathSegment(path.substring(_rpcMethodPathPrefix.length)) ??
    (throw RpcException.badRequest('RPC method in the path is malformed.'));
