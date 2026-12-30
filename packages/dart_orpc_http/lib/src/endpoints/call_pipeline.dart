import 'dart:async';
import 'dart:io';

import 'package:dart_orpc_core/dart_orpc_core.dart';

import '../message/json_response.dart';
import '../message/rpc_http_request.dart';
import '../message/rpc_http_response.dart';
import '../message/sse_body.dart';
import '../server/request_tracker.dart';
import 'multipart_inputs.dart';
import 'request_context.dart';

/// What the RPC and REST endpoints share: how a call gets its context, and
/// how its events and failures are answered.
final class CallPipeline {
  const CallPipeline({
    required this.bindings,
    required this.contextFactory,
    required this.multipartInputs,
    required this.encodeJson,
    required this.mapError,
    required this.sseHeartbeatInterval,
    required this.sseFlushEachChunk,
  });

  final RpcContextBindings bindings;
  final RpcContextFactory? contextFactory;
  final MultipartInputs multipartInputs;
  final Object Function(Object?) encodeJson;
  final RpcErrorMapper? mapError;
  final Duration sseHeartbeatInterval;
  final bool sseFlushEachChunk;

  /// The context of the call [request] makes at the normalized [path].
  FutureOr<RpcContext> contextFor(
    RpcHttpRequest request, {
    required String path,
  }) => buildRequestContext(
    request,
    path: path,
    bindings: bindings,
    contextFactory: contextFactory,
  );

  /// Answers with [events] as server-sent events. [headers] are added to,
  /// and replace, the event stream's own.
  RpcHttpResponse eventStream(
    Stream<Object?> events, {
    required RpcHttpRequest request,
    required RpcContext context,
    int statusCode = HttpStatus.ok,
    Map<String, String> headers = const {},
    String? cursorKey,
  }) => RpcHttpResponse.streaming(
    statusCode: statusCode,
    headers: {
      'content-type': 'text/event-stream; charset=utf-8',
      'cache-control': 'no-cache',
      'connection': 'keep-alive',
      'x-accel-buffering': 'no',
      ...headers,
    },
    body: encodeSseResponseBody(
      events,
      cursorKey: cursorKey,
      heartbeatInterval: sseHeartbeatInterval,
      cancellation: context.cancellation,
      onError: request.onError,
      mapError: mapError,
      onStopping: (stopped) => trackHandler(request, stopped),
    ),
    flushEachChunk: sseFlushEachChunk,
  );

  /// Reports [error] and answers it: an [RpcException] as itself, anything
  /// else as what [mapError] makes of it, else a generic internal error.
  RpcHttpResponse failure(
    Object error,
    StackTrace stack,
    RpcHttpRequest request,
  ) {
    request.onError?.call(error, stack);
    return requestErrorResponse(
      toRpcException(error, stack, mapError: mapError),
      request,
    );
  }
}
