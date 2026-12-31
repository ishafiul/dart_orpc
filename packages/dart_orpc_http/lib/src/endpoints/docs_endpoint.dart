import 'dart:io';
import 'dart:typed_data';

import '../message/json_response.dart';
import '../message/rpc_http_request.dart';
import '../message/rpc_http_response.dart';
import '../routing/request_path.dart';
import 'basic_auth.dart';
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
        ? requireBasicAuth(request, basicAuth)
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
