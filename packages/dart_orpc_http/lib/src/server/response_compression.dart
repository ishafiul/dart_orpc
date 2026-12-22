import 'dart:convert';
import 'dart:io';

import '../message/rpc_http_request.dart';
import '../message/rpc_http_response.dart';

/// [response] gzipped when its type is worth compressing and [request]
/// accepts it. Either way, `vary` says the answer depends on
/// `accept-encoding`.
RpcHttpResponse compressResponse(
  RpcHttpRequest request,
  RpcHttpResponse response,
) {
  if (!_isCompressible(response)) return response;
  final headers = <String, String>{...response.headers};
  _varyByEncoding(headers);
  if (!_acceptsGzip(lookupRestHeader(request.headers, 'accept-encoding'))) {
    return response.copyWith(headers: headers);
  }
  headers.removeWhere((key, _) => key.toLowerCase() == 'content-length');
  headers['content-encoding'] = 'gzip';
  if (request.method == 'HEAD') return response.copyWith(headers: headers);
  switch (response.content) {
    case RpcBufferedHttpBody(:final value):
      if (value == null) return response.copyWith(headers: headers);
      final encoded = gzip.encode(
        value is List<int> ? value : utf8.encode(value.toString()),
      );
      headers['content-length'] = '${encoded.length}';
      return response.copyWith(
        headers: headers,
        content: RpcBufferedHttpBody(encoded),
      );
    case RpcStreamingHttpBody(:final chunks, :final flushEachChunk):
      return response.copyWith(
        headers: headers,
        content: RpcStreamingHttpBody(
          chunks.transform(gzip.encoder),
          flushEachChunk: flushEachChunk,
        ),
      );
  }
}

const _compressibleTypes = {
  'application/json',
  'application/javascript',
  'application/xml',
  'image/svg+xml',
};

/// Whether [response] has a whole, unencoded body of a textual type. Events
/// are left out: compressing would delay them.
bool _isCompressible(RpcHttpResponse response) {
  final contentType =
      lookupRestHeader(
        response.headers,
        'content-type',
      )?.split(';').first.toLowerCase() ??
      '';
  final isText =
      (contentType.startsWith('text/') && contentType != 'text/event-stream') ||
      _compressibleTypes.contains(contentType) ||
      contentType.endsWith('+json');
  return isText &&
      response.statusCode != HttpStatus.partialContent &&
      response.statusCode != HttpStatus.noContent &&
      response.statusCode != HttpStatus.notModified &&
      lookupRestHeader(response.headers, 'content-encoding') == null;
}

/// Adds `Accept-Encoding` to the `vary` of [headers].
void _varyByEncoding(Map<String, String> headers) {
  final vary = [
    ...?lookupRestHeader(
      headers,
      'vary',
    )?.split(',').map((value) => value.trim()),
  ];
  if (!vary.any(
    (value) => value.toLowerCase() == 'accept-encoding' || value == '*',
  )) {
    vary.add('Accept-Encoding');
  }
  headers.removeWhere((key, _) => key.toLowerCase() == 'vary');
  headers['vary'] = vary.join(', ');
}

/// Whether an `accept-encoding` header takes gzip, by name or by `*`.
bool _acceptsGzip(String? header) {
  double? gzipQuality;
  double? wildcardQuality;
  for (final value in (header ?? '').split(',')) {
    final parts = value.trim().toLowerCase().split(';');
    final quality = _qualityOf(parts.skip(1));
    if (parts.first == 'gzip') gzipQuality = quality;
    if (parts.first == '*') wildcardQuality = quality;
  }
  return (gzipQuality ?? wildcardQuality ?? 0) > 0;
}

/// The `q` among [parameters], 1 when it is absent and 0 when it is invalid.
double _qualityOf(Iterable<String> parameters) {
  var quality = 1.0;
  for (final parameter in parameters) {
    final pair = parameter.trim().split('=');
    if (pair.first == 'q') {
      quality = pair.length == 2 ? double.tryParse(pair[1]) ?? 0 : 0;
    }
  }
  return quality.isFinite && quality >= 0 && quality <= 1 ? quality : 0;
}
