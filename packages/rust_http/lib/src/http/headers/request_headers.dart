import 'dart:io';
import 'dart:typed_data';

import 'rust_http_headers.dart';

/// Headers of a request, read from the header block Rust wrote.
///
/// Each header in the block is `u16` name length, `u16` value length, the
/// lowercase name, the value. A lookup scans the block for one name, so a
/// handler that reads a few headers decodes no others; after
/// [_maxScans] lookups, or on [forEach], the block is decoded once.
///
/// Decoded headers are two lists in block order, searched in order: a
/// request has a few dozen names at most, and common names are constants,
/// so a lookup is mostly identity checks. That is cheaper than building
/// and hashing a map for every request.
final class RequestHeaders extends RustHttpHeaders {
  /// Headers over [raw], a view into the request batch.
  RequestHeaders(Uint8List raw, {required bool http10})
    : _raw = raw,
      _http10 = http10;

  /// Lookups done by scanning before all headers are decoded. A scan that
  /// finds nothing allocates nothing, and a few scans cost less than a
  /// decode.
  static const int _maxScans = 4;

  Uint8List? _raw;
  final bool _http10;
  List<String>? _names;
  List<List<String>>? _values;
  int _scans = 0;

  @override
  bool get isHttp10 => _http10;

  /// Stops viewing the batch: keeps a copy of the raw bytes, or none once
  /// decoded.
  void detach() {
    final raw = _raw;
    if (raw == null) return;
    _raw = _names == null ? Uint8List.fromList(raw) : null;
  }

  @override
  List<String>? lookup(String name) {
    if (_names == null) {
      if (++_scans <= _maxScans) return _scan(_raw!, name);
      _decode();
    }
    final index = _indexOf(_names!, name);
    return index < 0 ? null : _values![index];
  }

  /// Where [name] is in [names], or -1. Strings keep their hash code, so
  /// comparing it first makes a mismatch cheap.
  static int _indexOf(List<String> names, String name) {
    final hash = name.hashCode;
    for (var i = 0; i < names.length; i++) {
      final candidate = names[i];
      if (identical(candidate, name) ||
          (candidate.hashCode == hash && candidate == name)) {
        return i;
      }
    }
    return -1;
  }

  @override
  void forEach(void Function(String name, List<String> values) action) {
    if (_names == null) _decode();
    final names = _names!;
    final values = _values!;
    for (var i = 0; i < names.length; i++) {
      action(names[i], values[i]);
    }
  }

  @override
  int get contentLength {
    final text = value(HttpHeaders.contentLengthHeader);
    return text == null ? -1 : int.tryParse(text) ?? -1;
  }

  @override
  bool get chunkedTransferEncoding =>
      value(HttpHeaders.transferEncodingHeader)
          ?.toLowerCase()
          .contains('chunked') ??
      false;

  void _decode() {
    final b = _raw!;
    final names = <String>[];
    final values = <List<String>>[];
    var at = 0;
    while (at + 4 <= b.length) {
      final nameEnd = at + 4 + (b[at] | b[at + 1] << 8);
      final end = nameEnd + (b[at + 2] | b[at + 3] << 8);
      final name = _name(b, at + 4, nameEnd);
      final value = String.fromCharCodes(b, nameEnd, end);
      final index = _indexOf(names, name);
      if (index < 0) {
        names.add(name);
        values.add([value]);
      } else {
        values[index].add(value);
      }
      at = end;
    }
    _names = names;
    _values = values;
  }

  /// The name at `b[start..end]`: a constant for a common header, so the
  /// decode allocates no string for it and its hash is already known.
  static String _name(Uint8List b, int start, int end) {
    final length = end - start;
    if (length < _commonByLength.length) {
      for (final name in _commonByLength[length]) {
        if (_matches(b, start, name)) return name;
      }
    }
    return String.fromCharCodes(b, start, end);
  }

  /// Names browsers, proxies and API clients send, lowercase, by length.
  static final List<List<String>> _commonByLength = () {
    const names = [
      'te',
      'dnt',
      'host',
      'range',
      'accept',
      'cookie',
      'origin',
      'pragma',
      'referer',
      'upgrade',
      'priority',
      'x-real-ip',
      'sec-ch-ua',
      'connection',
      'user-agent',
      'traceparent',
      'content-type',
      'x-request-id',
      'authorization',
      'cache-control',
      'if-none-match',
      'content-length',
      'sec-fetch-dest',
      'sec-fetch-mode',
      'sec-fetch-site',
      'sec-fetch-user',
      'accept-encoding',
      'accept-language',
      'x-forwarded-for',
      'sec-ch-ua-mobile',
      'x-forwarded-host',
      'x-forwarded-proto',
      'sec-websocket-key',
      'transfer-encoding',
      'if-modified-since',
      'sec-ch-ua-platform',
      'sec-websocket-version',
      'sec-websocket-protocol',
      'sec-websocket-extensions',
      'upgrade-insecure-requests',
    ];
    final longest = names.fold(0, (m, n) => n.length > m ? n.length : m);
    final out = List.generate(longest + 1, (_) => <String>[]);
    for (final name in names) {
      out[name.length].add(name);
    }
    return out;
  }();

  static List<String>? _scan(Uint8List b, String name) {
    List<String>? out;
    var at = 0;
    while (at + 4 <= b.length) {
      final nameLength = b[at] | b[at + 1] << 8;
      final nameEnd = at + 4 + nameLength;
      final end = nameEnd + (b[at + 2] | b[at + 3] << 8);
      if (nameLength == name.length && _matches(b, at + 4, name)) {
        (out ??= []).add(String.fromCharCodes(b, nameEnd, end));
      }
      at = end;
    }
    return out;
  }

  static bool _matches(Uint8List b, int at, String name) {
    for (var i = 0; i < name.length; i++) {
      if (b[at + i] != name.codeUnitAt(i)) return false;
    }
    return true;
  }

  Never _immutable() =>
      throw const HttpException('HTTP headers are not mutable');

  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) =>
      _immutable();

  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) =>
      _immutable();

  @override
  void remove(String name, Object value) => _immutable();

  @override
  void removeAll(String name) => _immutable();

  @override
  void clear() => _immutable();

  @override
  set contentLength(int length) => _immutable();

  @override
  set chunkedTransferEncoding(bool chunked) => _immutable();

  @override
  set contentType(ContentType? type) => _immutable();

  @override
  set persistentConnection(bool keep) => _immutable();

  @override
  set date(DateTime? date) => _immutable();

  @override
  set expires(DateTime? expires) => _immutable();

  @override
  set ifModifiedSince(DateTime? date) => _immutable();

  @override
  set host(String? host) => _immutable();

  @override
  set port(int? port) => _immutable();
}
