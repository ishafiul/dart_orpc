import 'dart:io';

sealed class RpcHttpBody {
  const RpcHttpBody();
}

final class RpcBufferedHttpBody extends RpcHttpBody {
  const RpcBufferedHttpBody(this.value);

  final Object? value;
}

final class RpcStreamingHttpBody extends RpcHttpBody {
  const RpcStreamingHttpBody(this.chunks, {this.flushEachChunk = true});

  final Stream<List<int>> chunks;

  /// Flush each chunk for low latency, or use HTTP buffering for throughput.
  final bool flushEachChunk;
}

final class RpcHttpResponse {
  const RpcHttpResponse({
    required this.statusCode,
    this.headers = const {},
    this.headerValues = const {},
    this.cookies = const [],
    Object? body,
  }) : _body = body,
       _stream = null,
       _flushEachChunk = true;

  RpcHttpResponse.streaming({
    required this.statusCode,
    this.headers = const {},
    this.headerValues = const {},
    this.cookies = const [],
    required Stream<List<int>> body,
    bool flushEachChunk = true,
  }) : _body = null,
       _stream = body,
       _flushEachChunk = flushEachChunk;

  final int statusCode;
  final Map<String, String> headers;

  /// Repeated headers such as Set-Cookie, kept separate instead of comma-joined.
  final Map<String, List<String>> headerValues;
  final List<Cookie> cookies;

  factory RpcHttpResponse.redirect(
    Uri location, {
    int statusCode = HttpStatus.found,
  }) {
    if (statusCode < 300 || statusCode > 399 || statusCode == 304) {
      throw ArgumentError.value(statusCode, 'statusCode');
    }
    return RpcHttpResponse(
      statusCode: statusCode,
      headers: {'location': location.toString()},
    );
  }

  /// Sends [file] as an attachment named [filename], by default the file's
  /// own name.
  ///
  /// A name outside ASCII is sent as UTF-8 (`filename*`, RFC 6266) next to
  /// an ASCII fallback. A control character other than a tab throws an
  /// [ArgumentError].
  static Future<RpcHttpResponse> download(
    File file, {
    String? filename,
    String contentType = 'application/octet-stream',
  }) async {
    final name = filename ?? file.uri.pathSegments.last;
    if (name.contains(RegExp(r'[\x00-\x08\x0a-\x1f\x7f]'))) {
      throw ArgumentError.value(name, 'filename');
    }
    return RpcHttpResponse.streaming(
      statusCode: HttpStatus.ok,
      headers: {
        'content-type': contentType,
        'content-length': '${await file.length()}',
        'content-disposition': _attachment(name),
      },
      body: file.openRead(),
      flushEachChunk: false,
    );
  }

  static String _attachment(String name) {
    final fallback = name
        .replaceAll(RegExp(r'[^\x00-\x7f]', unicode: true), '_')
        .replaceAll('\\', '\\\\')
        .replaceAll('"', '\\"');
    final plain = 'attachment; filename="$fallback"';
    if (!name.contains(RegExp(r'[^\x00-\x7f]'))) return plain;
    // `encodeComponent` keeps some characters RFC 8187 wants encoded.
    final encoded = Uri.encodeComponent(name).replaceAllMapped(
      RegExp(r"['()*]"),
      (match) => '%${match[0]!.codeUnitAt(0).toRadixString(16).toUpperCase()}',
    );
    return "$plain; filename*=UTF-8''$encoded";
  }

  final Object? _body;
  final Stream<List<int>>? _stream;
  final bool _flushEachChunk;

  RpcHttpBody get content => _stream == null
      ? RpcBufferedHttpBody(_body)
      : RpcStreamingHttpBody(_stream, flushEachChunk: _flushEachChunk);

  Object? get body => _stream ?? _body;

  bool get isStreaming => _stream != null;

  RpcHttpResponse copyWith({
    int? statusCode,
    Map<String, String>? headers,
    Map<String, List<String>>? headerValues,
    List<Cookie>? cookies,
    RpcHttpBody? content,
  }) {
    final effectiveContent = content ?? this.content;
    return switch (effectiveContent) {
      RpcBufferedHttpBody(:final value) => RpcHttpResponse(
        statusCode: statusCode ?? this.statusCode,
        headers: headers ?? this.headers,
        headerValues: headerValues ?? this.headerValues,
        cookies: cookies ?? this.cookies,
        body: value,
      ),
      RpcStreamingHttpBody(:final chunks, :final flushEachChunk) =>
        RpcHttpResponse.streaming(
          statusCode: statusCode ?? this.statusCode,
          headers: headers ?? this.headers,
          headerValues: headerValues ?? this.headerValues,
          cookies: cookies ?? this.cookies,
          body: chunks,
          flushEachChunk: flushEachChunk,
        ),
    };
  }
}
