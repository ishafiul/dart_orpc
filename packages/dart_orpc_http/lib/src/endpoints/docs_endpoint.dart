import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../message/json_response.dart';
import '../message/rpc_http_request.dart';
import '../message/rpc_http_response.dart';
import '../routing/request_path.dart';
import 'endpoint_options.dart';

/// Serves the OpenAPI document and the docs page that shows it.
final class DocsEndpoint {
  /// [openApiDocument] is the encoded document, a startup snapshot shared by
  /// all requests.
  DocsEndpoint({
    required String openApiPath,
    required Object? openApiDocument,
    required String docsPath,
    required String? docsHtml,
    required RpcHttpBasicAuth? basicAuth,
  }) : _openApiPath = normalizePath(openApiPath),
       _openApiDocument = openApiDocument is List<int>
           ? Uint8List.fromList(openApiDocument).asUnmodifiableView()
           : openApiDocument,
       _docsPath = normalizePath(docsPath),
       _docsHtml = docsHtml,
       _basicAuth = basicAuth;

  final String _openApiPath;
  final Object? _openApiDocument;
  final String _docsPath;
  final String? _docsHtml;
  final RpcHttpBasicAuth? _basicAuth;

  /// The refusal of a request for the docs without their credentials, or
  /// null when it may go on or asks for something else.
  RpcHttpResponse? unauthorized(
    RpcHttpRequest request, {
    required String path,
  }) {
    final basicAuth = _basicAuth;
    return basicAuth != null && (path == _openApiPath || path == _docsPath)
        ? _requireBasicAuth(request, basicAuth)
        : null;
  }

  /// Answers a request for the document or the page, or returns null.
  RpcHttpResponse? handle(RpcHttpRequest request, {required String path}) {
    if (path == _openApiPath) {
      return _document(
        request,
        name: 'OpenAPI',
        contentType: 'application/json; charset=utf-8',
        body: _openApiDocument,
      );
    }
    if (path == _docsPath) {
      return _document(
        request,
        name: 'Docs',
        contentType: 'text/html; charset=utf-8',
        body: _docsHtml,
      );
    }
    return null;
  }
}

/// Answers `GET` and `HEAD` with [body], and `404` when there is none.
RpcHttpResponse _document(
  RpcHttpRequest request, {
  required String name,
  required String contentType,
  required Object? body,
}) {
  if (body == null) return notFoundResponse;
  if (!isReadRequest(request)) {
    return methodNotAllowedResponse(
      '$name endpoint only accepts GET and HEAD requests.',
      allow: 'GET, HEAD',
    );
  }
  return RpcHttpResponse(
    statusCode: HttpStatus.ok,
    headers: {'content-type': contentType},
    body: body,
  );
}

/// The refusal of [request], or null when it has the credentials.
RpcHttpResponse? _requireBasicAuth(
  RpcHttpRequest request,
  RpcHttpBasicAuth basicAuth,
) {
  final authorization = lookupRestHeader(request.headers, 'authorization');
  if (authorization == null) {
    return _unauthorizedResponse(basicAuth.realm);
  }

  const prefix = 'basic ';
  if (authorization.length < prefix.length ||
      authorization.substring(0, prefix.length).toLowerCase() != prefix) {
    return _unauthorizedResponse(basicAuth.realm);
  }

  final encoded = authorization.substring(prefix.length).trim();
  if (encoded.isEmpty) {
    return _unauthorizedResponse(basicAuth.realm);
  }

  late final String decoded;
  try {
    decoded = utf8.decode(base64Decode(encoded));
  } catch (_) {
    return _unauthorizedResponse(basicAuth.realm);
  }

  final separatorIndex = decoded.indexOf(':');
  if (separatorIndex == -1) {
    return _unauthorizedResponse(basicAuth.realm);
  }

  // Compares both either way, so the time does not tell which one is wrong.
  final hasUsername = _equalInConstantTime(
    decoded.substring(0, separatorIndex),
    basicAuth.username,
  );
  final hasPassword = _equalInConstantTime(
    decoded.substring(separatorIndex + 1),
    basicAuth.password,
  );
  if (!hasUsername || !hasPassword) {
    return _unauthorizedResponse(basicAuth.realm);
  }

  return null;
}

/// Whether [sent] is [secret]. Its time depends on the length of [sent] only,
/// not on how much of it is right, so it can't be used to guess [secret].
bool _equalInConstantTime(String sent, String secret) {
  final left = utf8.encode(sent);
  final right = utf8.encode('$secret\x00');
  var difference = left.length ^ (right.length - 1);
  for (var index = 0; index < left.length; index++) {
    difference |= left[index] ^ right[index % right.length];
  }
  return difference == 0;
}

RpcHttpResponse _unauthorizedResponse(String realm) {
  final escapedRealm = realm.replaceAll('"', r'\"');
  return RpcHttpResponse(
    statusCode: HttpStatus.unauthorized,
    headers: {
      'content-type': 'text/plain; charset=utf-8',
      'www-authenticate': 'Basic realm="$escapedRealm"',
    },
    body: 'Unauthorized',
  );
}
