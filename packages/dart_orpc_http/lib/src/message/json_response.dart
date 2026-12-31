import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dart_orpc_core/dart_orpc_core.dart';

import 'rpc_http_request.dart';
import 'rpc_http_response.dart';

/// [error] as the answer to [request], reporting dropped details to it.
RpcHttpResponse requestErrorResponse(
  RpcException error,
  RpcHttpRequest request,
) {
  return rpcHttpErrorResponse(error, onError: request.onError);
}

/// Shared adapter error encoding; the wire code always comes from core.
///
/// Details go through [encodeRpcError]. When they cannot be encoded the
/// response keeps the real code without details, and the
/// [RpcErrorDetailsEncodingException] is passed to [onError].
RpcHttpResponse rpcHttpErrorResponse(
  RpcException error, {
  Map<String, String> headers = const {},
  void Function(Object error, StackTrace stackTrace)? onError,
}) {
  final encoding = encodeRpcError(error);
  final detailsError = encoding.detailsError;
  if (detailsError != null) {
    onError?.call(detailsError, encoding.detailsStackTrace!);
  }
  return jsonResponse(
    error.statusCode,
    encoding.json,
    extraHeaders: {
      'retry-after': ?error.retryAfterSeconds?.toString(),
      ...headers,
    },
  );
}

// One writer per isolate, reused for every response so encoding allocates
// only the exact-size result. Encoding is synchronous, so the writer is busy
// only while a toJson or toJsonBytes call nests another encode; that nested
// call gets its own writer.
final RpcJsonWriter _scratchJsonWriter = RpcJsonWriter();
bool _scratchJsonWriterBusy = false;

/// [value] as UTF-8 JSON.
Uint8List encodeJsonBytes(Object? value) {
  if (_scratchJsonWriterBusy) {
    return (RpcJsonWriter()..writeValue(value)).takeBytes();
  }
  final writer = _scratchJsonWriter;
  _scratchJsonWriterBusy = true;
  try {
    writer.writeValue(value);
    return writer.toBytes();
  } finally {
    writer.clear();
    _scratchJsonWriterBusy = false;
  }
}

/// A JSON answer whose body [encodeJson] makes from [body].
RpcHttpResponse jsonResponse(
  int statusCode,
  Map<String, Object?> body, {
  Map<String, String> extraHeaders = const {},
  Object Function(Object?) encodeJson = jsonEncode,
}) {
  return RpcHttpResponse(
    statusCode: statusCode,
    body: encodeJson(body),
    headers: {
      'content-type': 'application/json; charset=utf-8',
      ...extraHeaders,
    },
  );
}

/// The answer to a path nothing serves: a `NOT_FOUND` error envelope, like
/// every other error.
final notFoundResponse = jsonResponse(
  HttpStatus.notFound,
  encodeRpcError(RpcException.notFound('No endpoint matches this path.')).json,
);

/// Whether [request] reads: a `GET`, or a `HEAD`, whose body the server drops.
bool isReadRequest(RpcHttpRequest request) =>
    request.method == 'GET' || request.method == 'HEAD';

/// The answer to a known path asked with a method it does not accept: a
/// `METHOD_NOT_ALLOWED` error envelope, with the methods it does accept in
/// [allow].
RpcHttpResponse methodNotAllowedResponse(
  String message, {
  required String allow,
}) => jsonResponse(
  HttpStatus.methodNotAllowed,
  encodeRpcError(RpcException.methodNotAllowed(message)).json,
  extraHeaders: {'allow': allow},
);
