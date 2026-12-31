import 'dart:convert';

import 'package:dart_orpc_core/dart_orpc_core.dart';

import '../media_type.dart';
import '../message/request_body.dart';
import '../message/rpc_http_request.dart';
import '../rest_values.dart';

/// The value of the query parameter [name], or `null` when it is not sent.
///
/// For a parameter that takes one value: sending it more than once is a
/// `BAD_REQUEST` with an `invalidType` issue, whose path is [inputKey], the
/// DTO JSON key the value fills, or else [name]. A list parameter reads
/// [RpcHttpRequest.queryParametersAll] instead.
String? lookupRestQueryParameter(
  RpcHttpRequest request,
  String name, {
  required String route,
  String? inputKey,
}) {
  final values = request.queryParametersAll[name];
  if (values != null && values.length > 1) {
    throw restDecodingError(
      'query parameter "$name" for "$route" must be sent only once.',
      path: [inputKey ?? name],
      code: 'invalidType',
    );
  }
  return request.queryParameters[name];
}

/// Decodes a REST JSON body with [decode].
///
/// Body failures are `BAD_REQUEST` with one issue at the root path:
/// `required` for a missing body, `invalidJson` for malformed JSON,
/// `nestedTooDeep` for JSON deeper than [maxJsonNestingDepth], and
/// `invalidBody` when [decode] throws something other than an
/// [RpcException]. An [RpcException] from [decode], such as one carrying
/// luthor validation issues, is rethrown unchanged.
T decodeRestBody<T>({
  required String rawBody,
  required String route,
  required String parameterName,
  required T Function(Object? rawJson) decode,
}) {
  final trimmedBody = rawBody.trim();
  if (trimmedBody.isEmpty) {
    if (null is T) {
      return null as T;
    }

    throw restDecodingError(
      'Missing required JSON body for "$route".',
      path: const [],
      code: 'required',
    );
  }

  final rawJson = _decodeRestBodyJson(trimmedBody, route: route);
  if (rawJson == null && null is T) {
    return null as T;
  }

  try {
    return decode(rawJson);
  } on RpcException {
    rethrow;
  } catch (_) {
    throw restDecodingError(
      'Failed to decode REST body parameter "$parameterName" for "$route".',
      path: const [],
      code: 'invalidBody',
    );
  }
}

/// Decodes one JSON value into the scalar [T].
///
/// Failures are `BAD_REQUEST` with one issue: `required` when the value is
/// missing, `invalidType` when its JSON type doesn't match. The issue path is
/// [issuePath], or `[name]` by default; pass `const []` when the value is the
/// whole request body.
T decodeRestJsonValue<T>({
  required Object? rawValue,
  required String source,
  required String name,
  required String route,
  List<Object>? issuePath,
}) {
  final typeName = '$T';
  final path = issuePath ?? <Object>[name];

  if (rawValue == null) {
    if (null is T) {
      return null as T;
    }

    throw restDecodingError(
      'Missing required $source "$name" for "$route".',
      path: path,
      code: 'required',
    );
  }

  if (typeName == 'String' || typeName == 'String?') {
    if (rawValue is String) {
      return rawValue as T;
    }
  } else if (typeName == 'int' || typeName == 'int?') {
    if (rawValue is int) {
      return rawValue as T;
    }
  } else if (typeName == 'double' || typeName == 'double?') {
    if (rawValue is num) {
      return rawValue.toDouble() as T;
    }
  } else if (typeName == 'bool' || typeName == 'bool?') {
    if (rawValue is bool) {
      return rawValue as T;
    }
  } else {
    throw RpcException.internalError(
      'Unsupported REST JSON value type "$typeName" for "$route".',
    );
  }

  throw restDecodingError(
    '$source "$name" for "$route" has an invalid JSON type.',
    path: path,
    code: 'invalidType',
  );
}

/// Decodes the JSON object body bound to a REST procedure's RPC input.
///
/// A blank body is an empty object. The body is decoded in one pass from its
/// bytes; malformed input falls back to the text path so errors match
/// [decodeRestBody]. The result is a fresh map that callers may extend.
JsonObject decodeRestRpcInputBody(
  RpcHttpRequest request, {
  required String route,
  required String parameterName,
}) {
  JsonObject slowPath() {
    final body = request.body;
    return body.trim().isEmpty
        ? <String, Object?>{}
        : Map<String, Object?>.from(
            decodeRestBody<JsonObject>(
              rawBody: body,
              route: route,
              parameterName: parameterName,
              decode: (rawJson) =>
                  expectJsonObject(rawJson, context: '$route body'),
            ),
          );
  }

  final contentType = lookupRestHeader(request.headers, 'content-type');
  if (isMultipartMediaType(contentType)) {
    final input = decodeMultipartBody(request, contentType!);
    if (input is! Map<String, Object?>) {
      throw restDecodingError(
        'Body for "$route" must be a JSON object.',
        path: const [],
        code: 'invalidType',
      );
    }
    return input;
  }
  final bytes = request.bodyBytes;
  if (isBlankJson(bytes)) return <String, Object?>{};
  if (isJsonNestedTooDeep(bytes)) return slowPath();
  final Object? rawJson;
  try {
    rawJson = utf8Json.convert(bytes);
  } on FormatException {
    return slowPath();
  }
  if (rawJson is! Map<String, Object?>) return slowPath();
  return rawJson;
}

Object? _decodeRestBodyJson(String rawBody, {required String route}) {
  if (isJsonNestedTooDeep(rawBody.codeUnits)) {
    throw restDecodingError(
      jsonNestedTooDeepMessage,
      path: const [],
      code: 'nestedTooDeep',
    );
  }
  try {
    return jsonDecode(rawBody);
  } on FormatException {
    throw restDecodingError(
      'REST request body for "$route" must be valid JSON.',
      path: const [],
      code: 'invalidJson',
    );
  }
}
