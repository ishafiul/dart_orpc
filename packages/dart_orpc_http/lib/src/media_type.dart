import 'package:dart_orpc_core/dart_orpc_core.dart';

/// Whether [header], a `Content-Type` value, names a JSON media type:
/// `application/json` or any `+json` type, whatever its case and parameters.
///
/// Works on index ranges, so it allocates nothing on the request path.
bool isJsonMediaType(String? header) {
  if (header == null) return false;
  final (start, end) = _essence(header);
  const json = 'application/json';
  const suffix = '+json';
  if (_equalsIgnoringCase(header, start, end, json)) return true;
  // `+json` alone is not a media type.
  return end - start > suffix.length &&
      _equalsIgnoringCase(header, end - suffix.length, end, suffix);
}

/// Whether [header], a `Content-Type` value, is `multipart/form-data`.
bool isMultipartMediaType(String? header) {
  if (header == null) return false;
  final (start, end) = _essence(header);
  return _equalsIgnoringCase(header, start, end, RpcMultipart.mediaType);
}

/// Whether [value], without surrounding spaces and tabs, equals
/// [lowercase], an ASCII lowercase token, ignoring ASCII case. Allocates
/// nothing.
bool equalsTokenIgnoringCase(String value, String lowercase) {
  var start = 0;
  var end = value.length;
  while (start < end && _isSpace(value.codeUnitAt(start))) {
    start++;
  }
  while (end > start && _isSpace(value.codeUnitAt(end - 1))) {
    end--;
  }
  return _equalsIgnoringCase(value, start, end, lowercase);
}

/// The range of the type and subtype in [header]: the part before any `;`,
/// without surrounding spaces and tabs.
(int, int) _essence(String header) {
  var end = header.indexOf(';');
  if (end < 0) end = header.length;
  var start = 0;
  while (start < end && _isSpace(header.codeUnitAt(start))) {
    start++;
  }
  while (end > start && _isSpace(header.codeUnitAt(end - 1))) {
    end--;
  }
  return (start, end);
}

bool _isSpace(int unit) => unit == 0x20 || unit == 0x09;

/// Whether `value.substring(start, end)` equals [lowercase], an ASCII
/// lowercase string, ignoring ASCII case.
bool _equalsIgnoringCase(String value, int start, int end, String lowercase) {
  if (end - start != lowercase.length) return false;
  for (var i = 0; i < lowercase.length; i++) {
    var unit = value.codeUnitAt(start + i);
    if (unit >= 0x41 && unit <= 0x5a) unit += 0x20;
    if (unit != lowercase.codeUnitAt(i)) return false;
  }
  return true;
}
