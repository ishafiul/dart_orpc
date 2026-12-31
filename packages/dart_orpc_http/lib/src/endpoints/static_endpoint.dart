import 'dart:io';

import '../message/json_response.dart';
import '../message/rpc_http_request.dart';
import '../message/rpc_http_response.dart';
import '../routing/request_path.dart';
import 'endpoint_options.dart';

/// Serves the files of [RpcHttpStaticOptions.directory], with validators and
/// single byte ranges. Symbolic links that lead out of it are not followed.
final class StaticEndpoint {
  StaticEndpoint(this._options) : _path = normalizePath(_options.path);

  final RpcHttpStaticOptions _options;
  final String _path;

  /// Answers a request at or under the static path, or returns null.
  Future<RpcHttpResponse>? handle(
    RpcHttpRequest request, {
    required String path,
  }) => _path == '/' || path == _path || path.startsWith('$_path/')
      ? _answer(request, path)
      : null;

  Future<RpcHttpResponse> _answer(RpcHttpRequest request, String path) async {
    if (!isReadRequest(request)) {
      return methodNotAllowedResponse(
        'Static assets only accept GET or HEAD requests.',
        allow: 'GET, HEAD',
      );
    }

    final names = _fileNamesOf(path.substring(_path == '/' ? 0 : _path.length));
    if (names == null || (!_options.serveDotfiles && names.any(_isHidden))) {
      return notFoundResponse;
    }
    final found = await _findFile(names);
    if (found == null) return notFoundResponse;
    final (:file, :isDefaultDocument) = found;
    final stat = await file.stat();
    if (stat.type != FileSystemEntityType.file) return notFoundResponse;
    if (isDefaultDocument) {
      if (_directoryLocation(request) case final location?) {
        return RpcHttpResponse(
          statusCode: HttpStatus.movedPermanently,
          headers: {
            'location': location,
            'cache-control': _options.cacheControl,
          },
        );
      }
    }
    return _serveFile(file, stat, request);
  }

  /// The file at [names], or the default document of the directory there,
  /// when it is inside the served directory.
  Future<({File file, bool isDefaultDocument})?> _findFile(
    List<String> names,
  ) async {
    final base = Directory(_options.directory);
    if (!await base.exists()) return null;
    final basePath = await _resolveExistingEntityPath(base);
    if (basePath == null) return null;

    final path = [basePath, ...names].join(Platform.pathSeparator);
    final file = File(path);
    if (await file.exists()) {
      return await _isWithinBase(basePath, file)
          ? (file: file, isDefaultDocument: false)
          : null;
    }
    final directory = Directory(path);
    if (!await directory.exists() ||
        !await _isWithinBase(basePath, directory)) {
      return null;
    }
    final index = File(
      '$path${Platform.pathSeparator}${_options.defaultDocument}',
    );
    return await index.exists() && await _isWithinBase(basePath, index)
        ? (file: index, isDefaultDocument: true)
        : null;
  }

  RpcHttpResponse _serveFile(File file, FileStat stat, RpcHttpRequest request) {
    final etag =
        'W/"${stat.modified.microsecondsSinceEpoch.toRadixString(16)}-'
        '${stat.size.toRadixString(16)}"';
    final headers = {
      'content-type': _contentTypeOf(file.path),
      'cache-control': _options.cacheControl,
      'etag': etag,
      'last-modified': HttpDate.format(stat.modified),
      'accept-ranges': 'bytes',
    };

    if (_isFileNotModified(request, etag, stat.modified)) {
      return RpcHttpResponse(
        statusCode: HttpStatus.notModified,
        headers: headers,
      );
    }
    if (_requestedRange(request, stat.modified) case final range?) {
      return _serveRange(file, stat.size, range, headers);
    }
    headers['content-length'] = '${stat.size}';
    if (request.method == 'HEAD') {
      return RpcHttpResponse(statusCode: HttpStatus.ok, headers: headers);
    }
    return RpcHttpResponse.streaming(
      statusCode: HttpStatus.ok,
      headers: headers,
      body: file.openRead(),
      flushEachChunk: false,
    );
  }
}

/// The decoded segments of [path], or null when one can't be the name of a
/// file. Checked before the file system sees them, since a name such as
/// `..`, or `\\host` on Windows, leads elsewhere.
List<String>? _fileNamesOf(String path) {
  final names = <String>[];
  for (final segment in splitPathSegments(path)) {
    final name = decodePathSegment(segment);
    if (name == null ||
        name == '.' ||
        name == '..' ||
        _notInFileNames.hasMatch(name)) {
      return null;
    }
    names.add(name);
  }
  return names;
}

/// Where the directory [request] asks for is, when it left out the `/` at the
/// end: without it, a browser resolves the page's relative links against the
/// parent. Null when the `/` is there.
///
/// The location is relative, so a prefix that a proxy removed stays, and it
/// cannot lead to another host.
String? _directoryLocation(RpcHttpRequest request) {
  final uri = request.uri;
  // The path as the client sent it: middleware can have rewritten the other.
  final path = uri?.path ?? request.path;
  if (path.endsWith('/') || request.path.endsWith('/')) return null;
  final segments = splitPathSegments(path);
  if (segments.isEmpty) return null;
  final name = decodePathSegment(segments.last);
  if (name == null) return null;
  final query = uri != null && uri.hasQuery ? '?${uri.query}' : '';
  return './${Uri.encodeComponent(name)}/$query';
}

bool _isHidden(String name) => name.startsWith('.') && name != '.well-known';

final _notInFileNames = Platform.isWindows
    ? RegExp(
        r'[\x00-\x1f<>:"/\\|?*]|[. ]$|'
        r'^(con|prn|aux|nul|com\d|lpt\d)(\.|$)',
        caseSensitive: false,
      )
    : RegExp(r'[\x00/]');

/// A single `bytes=` range as sent: `first-last`, `first-`, or `-last` for
/// the final `last` bytes. A number too large to parse is null too.
typedef _ByteRange = ({bool isSuffix, bool isOpen, int? first, int? last});

/// The range [request] asks for, or null when the whole file answers it: no
/// range, several, a malformed one, or an `If-Range` that no longer holds.
_ByteRange? _requestedRange(RpcHttpRequest request, DateTime modified) {
  final range = lookupRestHeader(request.headers, 'range');
  if (request.method != 'GET' ||
      range == null ||
      !_ifRangeHolds(request, modified)) {
    return null;
  }
  final match = _singleByteRange.firstMatch(range);
  if (match == null) return null;
  final first = match[1]!;
  final last = match[2]!;
  if (first.isEmpty && last.isEmpty) return null;
  return (
    isSuffix: first.isEmpty,
    isOpen: last.isEmpty,
    first: int.tryParse(first),
    last: int.tryParse(last),
  );
}

final _singleByteRange = RegExp(r'^bytes=(\d*)-(\d*)$');

/// Whether `If-Range` is absent or a date the file has not changed since.
/// Entity tags never match: ours are weak, and ranges need a strong one.
bool _ifRangeHolds(RpcHttpRequest request, DateTime modified) {
  final ifRange = lookupRestHeader(request.headers, 'if-range');
  if (ifRange == null) return true;
  if (ifRange.startsWith('W/') || ifRange.startsWith('"')) return false;
  return _isUnmodifiedSince(modified, ifRange);
}

RpcHttpResponse _serveRange(
  File file,
  int size,
  _ByteRange range,
  Map<String, String> headers,
) {
  final (:isSuffix, :isOpen, :first, :last) = range;
  final start = isSuffix ? size - (last ?? 0) : first ?? size;
  final end = isSuffix || isOpen ? size - 1 : last ?? -1;
  final satisfiable =
      size > 0 &&
      end >= 0 &&
      (isSuffix ? (last ?? 0) > 0 : start < size && start <= end);
  if (!satisfiable) {
    return RpcHttpResponse(
      statusCode: HttpStatus.requestedRangeNotSatisfiable,
      headers: {...headers, 'content-range': 'bytes */$size'},
    );
  }
  final boundedStart = start < 0 ? 0 : start;
  final boundedEnd = end >= size ? size - 1 : end;
  return RpcHttpResponse.streaming(
    statusCode: HttpStatus.partialContent,
    headers: {
      ...headers,
      'content-range': 'bytes $boundedStart-$boundedEnd/$size',
      'content-length': '${boundedEnd - boundedStart + 1}',
    },
    body: file.openRead(boundedStart, boundedEnd + 1),
    flushEachChunk: false,
  );
}

bool _isFileNotModified(
  RpcHttpRequest request,
  String etag,
  DateTime modified,
) {
  final ifNoneMatch = lookupRestHeader(request.headers, 'if-none-match');
  if (ifNoneMatch != null) {
    return ifNoneMatch.split(',').any((value) {
      final candidate = value.trim();
      return candidate == '*' ||
          candidate == etag ||
          candidate == etag.substring(2);
    });
  }

  final ifModifiedSince = lookupRestHeader(
    request.headers,
    'if-modified-since',
  );
  return ifModifiedSince != null &&
      _isUnmodifiedSince(modified, ifModifiedSince);
}

/// Whether [modified] is no later than the HTTP [date], to the second. A
/// malformed date is false.
bool _isUnmodifiedSince(DateTime modified, String date) {
  try {
    return modified.millisecondsSinceEpoch ~/ 1000 <=
        HttpDate.parse(date).millisecondsSinceEpoch ~/ 1000;
  } on HttpException {
    return false;
  }
}

Future<String?> _resolveExistingEntityPath(FileSystemEntity entity) async {
  try {
    return await entity.resolveSymbolicLinks();
  } catch (_) {
    return null;
  }
}

/// Whether [entity], with symbolic links resolved, is inside [basePath].
Future<bool> _isWithinBase(String basePath, FileSystemEntity entity) async {
  final resolved = await _resolveExistingEntityPath(entity);
  return resolved != null && _isPathWithinBase(basePath, resolved);
}

bool _isPathWithinBase(String basePath, String targetPath) {
  final separator = Platform.pathSeparator;
  final normalizedBase = _trimTrailingSeparator(basePath, separator: separator);
  final normalizedTarget = _trimTrailingSeparator(
    targetPath,
    separator: separator,
  );

  if (normalizedBase == normalizedTarget) {
    return true;
  }

  return normalizedTarget.startsWith('$normalizedBase$separator');
}

String _trimTrailingSeparator(String path, {required String separator}) {
  if (path.length > separator.length && path.endsWith(separator)) {
    return path.substring(0, path.length - separator.length);
  }

  return path;
}

String _contentTypeOf(String path) =>
    _contentTypes[path.split('.').last.toLowerCase()] ??
    'application/octet-stream';

/// What browsers load from a web app. They refuse a module or a stylesheet of
/// another type.
const _contentTypes = {
  'html': 'text/html; charset=utf-8',
  'htm': 'text/html; charset=utf-8',
  'js': 'application/javascript; charset=utf-8',
  'mjs': 'application/javascript; charset=utf-8',
  'css': 'text/css; charset=utf-8',
  'json': 'application/json; charset=utf-8',
  'map': 'application/json; charset=utf-8',
  'webmanifest': 'application/manifest+json; charset=utf-8',
  'wasm': 'application/wasm',
  'txt': 'text/plain; charset=utf-8',
  'md': 'text/markdown; charset=utf-8',
  'csv': 'text/csv; charset=utf-8',
  'xml': 'application/xml; charset=utf-8',
  'pdf': 'application/pdf',
  'png': 'image/png',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'gif': 'image/gif',
  'webp': 'image/webp',
  'avif': 'image/avif',
  'svg': 'image/svg+xml',
  'ico': 'image/x-icon',
  'woff': 'font/woff',
  'woff2': 'font/woff2',
  'ttf': 'font/ttf',
  'otf': 'font/otf',
  'mp3': 'audio/mpeg',
  'wav': 'audio/wav',
  'mp4': 'video/mp4',
  'webm': 'video/webm',
};
