import 'dart:convert';

import 'package:dart_orpc_core/dart_orpc_core.dart';

import 'rpc_http_request.dart';

/// The JSON document of a multipart body, with its files in place.
///
/// A malformed body is the client's mistake and becomes `BAD_REQUEST`,
/// whose message says what is wrong.
Object? decodeMultipartBody(RpcHttpRequest request, String contentType) {
  try {
    return RpcMultipart.decode(contentType, request.bodyBytes);
  } on FormatException catch (error) {
    throw RpcException.badRequest(
      'Multipart request body is invalid: ${error.message}',
    );
  }
}

/// Decodes JSON from its UTF-8 bytes in one pass.
final utf8Json = utf8.decoder.fuse(json.decoder);

/// Whether [bytes] hold nothing but JSON whitespace.
bool isBlankJson(List<int> bytes) {
  for (final byte in bytes) {
    if (byte != 0x20 && byte != 0x0a && byte != 0x0d && byte != 0x09) {
      return false;
    }
  }
  return true;
}
