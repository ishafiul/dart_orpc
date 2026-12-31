import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'json_nesting.dart';
import 'rpc_file.dart';

/// The `multipart/form-data` encoding of a JSON document that holds
/// [RpcFile]s, shared by clients and the HTTP adapter.
///
/// The body has one part named [jsonPartName] with the document, files
/// replaced by `null`, then one part per file, named by its JSON Pointer and
/// carrying its filename and media type. See [RpcFile].
abstract final class RpcMultipart {
  static const mediaType = 'multipart/form-data';
  static const jsonPartName = 'json';

  /// The default cap on the number of parts a body may have.
  static const defaultMaxParts = 64;

  /// Whether [contentType], a `Content-Type` value, is multipart form data.
  static bool matches(String? contentType) =>
      contentType != null &&
      contentType.split(';').first.trim().toLowerCase() == mediaType;

  /// Encodes [json] and its [files], as [extractRpcFiles] returns them.
  static ({String contentType, Uint8List body}) encode(
    Object? json,
    Map<String, RpcFile> files, {
    Random? random,
  }) {
    final jsonBytes = utf8.encode(jsonEncode(json));
    late String boundary;
    do {
      boundary = _newBoundary(random ?? _secureRandom);
    } while (_indexOf(jsonBytes, ascii.encode(boundary), 0) >= 0 ||
        files.values.any(
          (file) => _indexOf(file.bytes, ascii.encode(boundary), 0) >= 0,
        ));

    final body = BytesBuilder(copy: false);
    void part(String disposition, String contentType, List<int> bytes) {
      body
        ..add(ascii.encode('--$boundary\r\n'))
        ..add(utf8.encode('Content-Disposition: form-data; $disposition\r\n'))
        ..add(utf8.encode('Content-Type: ${_headerSafe(contentType)}\r\n\r\n'))
        ..add(bytes)
        ..add(_crlf);
    }

    part('name="$jsonPartName"', 'application/json; charset=utf-8', jsonBytes);
    for (final MapEntry(key: pointer, value: file) in files.entries) {
      part(
        'name="${_quoted(pointer)}"; filename="${_quoted(file.filename)}"',
        file.contentType,
        file.bytes,
      );
    }
    body.add(ascii.encode('--$boundary--\r\n'));
    return (
      contentType: '$mediaType; boundary=$boundary',
      body: body.takeBytes(),
    );
  }

  /// Decodes a body of [contentType] into the JSON document with its files
  /// set back in place.
  ///
  /// Throws a [FormatException] for a malformed body, JSON deeper than
  /// [maxJsonNestingDepth], a missing or repeated
  /// part, a file whose pointer does not name a `null` in the document, or
  /// more than [maxParts] parts.
  static Object? decode(
    String contentType,
    List<int> body, {
    int maxParts = defaultMaxParts,
  }) {
    final boundary = _boundary(contentType);
    Object? json;
    var hasJson = false;
    final files = <String, RpcFile>{};
    for (final part in _parts(body, boundary, maxParts)) {
      final filename = part.filename;
      if (filename == null) {
        if (part.name != jsonPartName || hasJson) {
          throw FormatException(
            'Multipart field "${part.name}" is not a file and not the single '
            '"$jsonPartName" part.',
          );
        }
        hasJson = true;
        if (isJsonNestedTooDeep(part.bytes)) {
          throw const FormatException(jsonNestedTooDeepMessage);
        }
        json = jsonDecode(utf8.decode(part.bytes));
      } else {
        if (files.containsKey(part.name)) {
          throw FormatException('Multipart file "${part.name}" is repeated.');
        }
        files[part.name] = RpcFile(
          filename: filename,
          bytes: part.bytes,
          contentType: part.contentType ?? RpcFile.defaultContentType,
        );
      }
    }
    if (!hasJson && !files.containsKey('')) {
      throw const FormatException(
        'Multipart body has no "$jsonPartName" part.',
      );
    }
    return insertRpcFiles(json, files);
  }
}

final class _Part {
  _Part(this.name, this.filename, this.contentType, this.bytes);

  final String name;
  final String? filename;
  final String? contentType;
  final Uint8List bytes;
}

Iterable<_Part> _parts(List<int> body, String boundary, int maxParts) sync* {
  final bytes = body is Uint8List ? body : Uint8List.fromList(body);
  final delimiter = ascii.encode('--$boundary');
  final nextDelimiter = ascii.encode('\r\n--$boundary');
  var position = delimiter.length;
  if (!_startsWith(bytes, 0, delimiter)) {
    final afterPreamble = _indexOf(bytes, nextDelimiter, 0);
    if (afterPreamble < 0) {
      throw const FormatException('Multipart body has no boundary delimiter.');
    }
    position = afterPreamble + nextDelimiter.length;
  }
  var count = 0;
  while (true) {
    if (_startsWith(bytes, position, _dashDash)) return;
    if (!_startsWith(bytes, position, _crlf)) {
      throw const FormatException('Multipart delimiter is malformed.');
    }
    if (++count > maxParts) {
      throw FormatException('Multipart body has more than $maxParts parts.');
    }
    final headersStart = position + 2;
    if (_startsWith(bytes, headersStart, _crlf)) {
      throw const FormatException('Multipart part has no headers.');
    }
    final headersEnd = _indexOf(bytes, _headerEnd, headersStart);
    if (headersEnd < 0) {
      throw const FormatException('Multipart part headers do not end.');
    }
    final contentStart = headersEnd + _headerEnd.length;
    final contentEnd = _indexOf(bytes, nextDelimiter, contentStart);
    if (contentEnd < 0) {
      throw const FormatException('Multipart body ends inside a part.');
    }
    yield _part(
      utf8.decode(bytes.sublist(headersStart, headersEnd)),
      Uint8List.sublistView(bytes, contentStart, contentEnd),
    );
    position = contentEnd + nextDelimiter.length;
  }
}

_Part _part(String headerBlock, Uint8List content) {
  String? disposition;
  String? contentType;
  for (final line in headerBlock.split('\r\n')) {
    final colon = line.indexOf(':');
    if (colon <= 0) {
      throw FormatException('Multipart header "$line" is malformed.');
    }
    final value = line.substring(colon + 1).trim();
    switch (line.substring(0, colon).trim().toLowerCase()) {
      case 'content-disposition':
        disposition = value;
      case 'content-type':
        contentType = value;
    }
  }
  if (disposition == null) {
    throw const FormatException('Multipart part has no Content-Disposition.');
  }
  final parameters = _parameters(disposition);
  final name = parameters['name'];
  if (parameters[''] != 'form-data' || name == null) {
    throw const FormatException(
      'Multipart part must be form-data with a name.',
    );
  }
  return _Part(name, parameters['filename'], contentType, content);
}

/// The parameters of a header value such as `form-data; name="a"`, with the
/// leading token under the empty key.
Map<String, String> _parameters(String value) {
  final result = <String, String>{};
  var index = 0;
  String token() {
    final start = index;
    while (index < value.length && !';='.contains(value[index])) {
      index++;
    }
    return value.substring(start, index).trim();
  }

  result[''] = token().toLowerCase();
  while (index < value.length) {
    index++;
    final key = token().toLowerCase();
    if (index >= value.length || value[index] != '=') {
      if (key.isNotEmpty) result[key] = '';
      continue;
    }
    index++;
    while (index < value.length && value[index] == ' ') {
      index++;
    }
    if (index < value.length && value[index] == '"') {
      final buffer = StringBuffer();
      index++;
      while (index < value.length && value[index] != '"') {
        if (value[index] == r'\' && index + 1 < value.length) index++;
        buffer.write(value[index++]);
      }
      if (index >= value.length) {
        throw const FormatException('Multipart header has an open quote.');
      }
      index++;
      while (index < value.length && value[index] != ';') {
        index++;
      }
      result[key] = buffer.toString();
    } else {
      result[key] = token();
    }
  }
  return result;
}

String _boundary(String contentType) {
  if (!RpcMultipart.matches(contentType)) {
    throw FormatException('"$contentType" is not ${RpcMultipart.mediaType}.');
  }
  final boundary = _parameters(contentType)['boundary'];
  if (boundary == null ||
      boundary.isEmpty ||
      boundary.length > 70 ||
      !_boundaryCharacters.hasMatch(boundary)) {
    throw const FormatException(
      'Multipart Content-Type has no valid boundary.',
    );
  }
  return boundary;
}

int _indexOf(List<int> bytes, List<int> pattern, int start) {
  final last = bytes.length - pattern.length;
  outer:
  for (var i = start; i <= last; i++) {
    for (var j = 0; j < pattern.length; j++) {
      if (bytes[i + j] != pattern[j]) continue outer;
    }
    return i;
  }
  return -1;
}

bool _startsWith(List<int> bytes, int position, List<int> prefix) {
  if (position + prefix.length > bytes.length) return false;
  for (var i = 0; i < prefix.length; i++) {
    if (bytes[position + i] != prefix[i]) return false;
  }
  return true;
}

String _newBoundary(Random random) =>
    'dart-orpc-${List.generate(24, (_) => random.nextInt(16).toRadixString(16)).join()}';

String _quoted(String value) =>
    _headerSafe(value.replaceAll(r'\', r'\\').replaceAll('"', r'\"'));

String _headerSafe(String value) => value.replaceAll(RegExp('[\r\n]'), ' ');

final _secureRandom = Random.secure();
final _boundaryCharacters = RegExp(r"^[0-9A-Za-z'()+_,\-./:=? ]+$");
const _crlf = [13, 10];
const _dashDash = [45, 45];
const _headerEnd = [13, 10, 13, 10];
