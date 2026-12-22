/// [path] with a leading `/` and without a trailing one.
String normalizePath(String path) {
  if (path.isEmpty) {
    return '/';
  }

  final normalized = path.startsWith('/') ? path : '/$path';
  if (normalized.length > 1 && normalized.endsWith('/')) {
    return normalized.substring(0, normalized.length - 1);
  }

  return normalized;
}

/// [segments] joined into a path, the key of an all-literal route.
String canonicalPathOf(List<String> segments) {
  return segments.isEmpty ? '/' : '/${segments.join('/')}';
}

/// [segment] percent-decoded, or null when its escapes are not UTF-8.
String? decodePathSegment(String segment) {
  if (!segment.contains('%')) return segment;
  try {
    return Uri.decodeComponent(segment);
  } on FormatException {
    return null;
  } on ArgumentError {
    // An escape next to an unencoded non-ASCII character.
    return null;
  }
}

/// See [RpcHttpRequest.decodedPath].
String decodeRequestPath(String path) {
  if (path.contains('//')) path = path.replaceAll(_repeatedSlashes, '/');
  if (!path.contains('%')) return path;
  return path
      .split('/')
      .map(
        (segment) =>
            decodePathSegment(segment)?.replaceAllMapped(
              _keptEncoded,
              (match) => Uri.encodeComponent(match[0]!),
            ) ??
            segment,
      )
      .join('/');
}

final _repeatedSlashes = RegExp('//+');

/// What [decodeRequestPath] leaves encoded: the separator, the escape character and
/// control characters, which would forge log lines.
final _keptEncoded = RegExp(r'[/%\x00-\x1f\x7f-\x9f]');

/// The non-empty segments of [path], in one fixed-length list. Counts first
/// so it allocates only the list and the segment strings, not the empty
/// pieces and iterator a `split('/').where(...)` chain makes.
List<String> splitPathSegments(String path) {
  final length = path.length;
  var count = 0;
  var inSegment = false;
  for (var index = 0; index < length; index++) {
    if (path.codeUnitAt(index) == 0x2f) {
      inSegment = false;
    } else if (!inSegment) {
      inSegment = true;
      count++;
    }
  }
  if (count == 0) {
    return const [];
  }

  final segments = List<String>.filled(count, '');
  var next = 0;
  var start = -1;
  for (var index = 0; index <= length; index++) {
    if (index == length || path.codeUnitAt(index) == 0x2f) {
      if (start >= 0) {
        segments[next++] = path.substring(start, index);
        start = -1;
      }
    } else if (start < 0) {
      start = index;
    }
  }
  return segments;
}
