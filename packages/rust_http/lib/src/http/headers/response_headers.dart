import 'dart:io';

import 'header_validation.dart';
import 'rust_http_headers.dart';

/// Mutable headers of a response, or the server's default headers.
///
/// A response starts as a view of the server defaults and copies them on
/// the first change to a default (copy on write), so a plain response
/// copies nothing. A content type and headers the defaults lack keep them
/// shared too: the server then writes cached bytes for "defaults plus this
/// type" and adds only those other headers.
final class ResponseHeaders extends RustHttpHeaders {
  /// Headers of a response that start as [defaults].
  ResponseHeaders(ResponseHeaders defaults)
    : _entries = defaults._map,
      _shared = true;

  /// An empty set, such as the server defaults.
  ResponseHeaders.empty() : _entries = {}, _shared = false;

  /// The defaults while shared, else this response's own map.
  Map<String, List<String>> _entries;
  bool _shared;

  /// The checked text of a content type set while still shared.
  String? _sharedTypeText;

  /// Headers set while still shared whose names the defaults lack.
  Map<String, List<String>>? _extra;

  int _contentLength = -1;
  bool _chunked = false;

  /// Counts changes, so a cache of encoded header bytes can tell it is old.
  int version = 0;

  static ContentType? _lastType;
  static String? _lastTypeText;

  @override
  bool get isHttp10 => false;

  /// Whether these are still the untouched defaults.
  bool get isShared => _shared && _sharedTypeText == null && _extra == null;

  /// Whether the defaults are unchanged: the lines are then the defaults,
  /// with [sharedTypeText] as the content type when set, plus
  /// [forEachExtraLine].
  bool get keepsDefaults => _shared;

  /// The content type set while the defaults are unchanged; else null.
  String? get sharedTypeText => _shared ? _sharedTypeText : null;

  /// Every header line beside the unchanged defaults and content type.
  void forEachExtraLine(void Function(String name, String value) write) {
    final extra = _extra;
    if (extra == null) return;
    for (final entry in extra.entries) {
      for (final value in entry.value) {
        write(entry.key, value);
      }
    }
  }

  Map<String, List<String>> get _map {
    if (_shared && (_sharedTypeText != null || _extra != null)) _unshare();
    return _entries;
  }

  /// Copies the shared defaults so they can change.
  void _unshare() {
    final type = _sharedTypeText;
    final extra = _extra;
    _sharedTypeText = null;
    _extra = null;
    _shared = false;
    _entries = {
      for (final entry in _entries.entries) entry.key: List.of(entry.value),
      if (type != null) HttpHeaders.contentTypeHeader: [type],
      ...?extra,
    };
  }

  /// Whether [name] can change without copying the defaults: the content
  /// type, or a header the defaults lack.
  bool _besideDefaults(String name) =>
      _shared &&
      (name == HttpHeaders.contentTypeHeader || !_entries.containsKey(name));

  Map<String, List<String>> _own() {
    version++;
    if (_shared) _unshare();
    return _entries;
  }

  @override
  List<String>? lookup(String name) {
    if (name == HttpHeaders.contentLengthHeader) {
      return _contentLength < 0 ? null : ['$_contentLength'];
    }
    final type = _sharedTypeText;
    if (type != null && name == HttpHeaders.contentTypeHeader) return [type];
    return _entries[name] ?? _extra?[name];
  }

  /// Every header line for the wire. `content-length` and
  /// `transfer-encoding` are left out: Rust frames the body.
  void forEachLine(void Function(String name, String value) write) {
    for (final entry in _map.entries) {
      for (final value in entry.value) {
        write(entry.key, value);
      }
    }
  }

  @override
  void forEach(void Function(String name, List<String> values) action) {
    _map.forEach(action);
    if (_contentLength >= 0) {
      action(HttpHeaders.contentLengthHeader, ['$_contentLength']);
    }
  }

  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) {
    name = checkHeaderName(name.toLowerCase());
    if (_setsLength(name, value)) return;
    // Check every value first: a bad one changes nothing.
    final values = _values(value);
    if (_besideDefaults(name) && name != HttpHeaders.contentTypeHeader) {
      version++;
      ((_extra ??= {})[name] ??= []).addAll(values);
      return;
    }
    (_own()[name] ??= []).addAll(values);
  }

  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {
    name = checkHeaderName(name.toLowerCase());
    if (_setsLength(name, value)) return;
    final values = _values(value);
    if (_besideDefaults(name)) {
      if (name != HttpHeaders.contentTypeHeader) {
        version++;
        (_extra ??= {})[name] = values;
        return;
      }
      if (values.length == 1) {
        version++;
        _sharedTypeText = values.single;
        return;
      }
    }
    _own()[name] = values;
  }

  @override
  void remove(String name, Object value) {
    name = name.toLowerCase();
    if (name == HttpHeaders.contentLengthHeader) {
      _contentLength = -1;
      return;
    }
    if (_besideDefaults(name) && name != HttpHeaders.contentTypeHeader) {
      final extra = _extra;
      final values = extra?[name];
      if (values == null) return;
      version++;
      values.remove(_text(value));
      if (values.isEmpty) extra!.remove(name);
      if (extra!.isEmpty) _extra = null;
      return;
    }
    final values = _own()[name];
    if (values == null) return;
    values.remove(_text(value));
    if (values.isEmpty) _entries.remove(name);
  }

  @override
  void removeAll(String name) {
    name = name.toLowerCase();
    if (name == HttpHeaders.contentLengthHeader) {
      _contentLength = -1;
      return;
    }
    if (_besideDefaults(name) && !_entries.containsKey(name)) {
      version++;
      if (name == HttpHeaders.contentTypeHeader) {
        _sharedTypeText = null;
      } else {
        _extra?.remove(name);
        if (_extra?.isEmpty ?? false) _extra = null;
      }
      return;
    }
    _own().remove(name);
  }

  @override
  void clear() {
    _own().clear();
    _contentLength = -1;
  }

  @override
  int get contentLength => _contentLength;

  @override
  set contentLength(int length) => _contentLength = length;

  @override
  bool get chunkedTransferEncoding => _chunked;

  @override
  set chunkedTransferEncoding(bool chunked) => _chunked = chunked;

  @override
  set contentType(ContentType? type) {
    if (type == null) {
      removeAll(HttpHeaders.contentTypeHeader);
      return;
    }
    // Apps set the same const types again and again: keep the checked
    // text of the last one. ContentType does not check its parts, so a
    // line break there would inject a header.
    if (!identical(type, _lastType)) {
      _lastTypeText = checkHeaderValue(type.toString());
      _lastType = type;
    }
    final text = _lastTypeText!;
    if (_shared) {
      _sharedTypeText = text;
    } else {
      set(HttpHeaders.contentTypeHeader, text);
    }
    cacheContentType(type, text);
  }

  @override
  set persistentConnection(bool keep) {
    if (keep) {
      removeAll(HttpHeaders.connectionHeader);
    } else {
      set(HttpHeaders.connectionHeader, 'close');
    }
  }

  @override
  set date(DateTime? date) => _setDate(HttpHeaders.dateHeader, date);

  @override
  set expires(DateTime? expires) =>
      _setDate(HttpHeaders.expiresHeader, expires);

  @override
  set ifModifiedSince(DateTime? date) =>
      _setDate(HttpHeaders.ifModifiedSinceHeader, date);

  @override
  set host(String? host) {
    if (host == null) {
      removeAll(HttpHeaders.hostHeader);
    } else {
      final port = this.port;
      set(HttpHeaders.hostHeader, port == null ? host : '$host:$port');
    }
  }

  @override
  set port(int? port) {
    final host = this.host;
    if (host != null) {
      set(HttpHeaders.hostHeader, port == null ? host : '$host:$port');
    }
  }

  void _setDate(String name, DateTime? date) {
    if (date == null) {
      removeAll(name);
    } else {
      set(name, HttpDate.format(date.toUtc()));
    }
  }

  /// `content-length` is kept as a number, like dart:io. Like dart:io, a
  /// list sets each value in turn: shelf passes `['17']`.
  bool _setsLength(String name, Object value) {
    if (name != HttpHeaders.contentLengthHeader) return false;
    final Iterable<Object?> values = value is Iterable<Object?>
        ? value
        : <Object?>[value];
    for (final Object? v in values) {
      _contentLength = v is int ? v : int.parse(_text(v));
    }
    return true;
  }

  static List<String> _values(Object value) {
    if (value is Iterable<Object?>) {
      return [for (final v in value) checkHeaderValue(_text(v))];
    }
    return [checkHeaderValue(_text(value))];
  }

  static String _text(Object? value) =>
      value is DateTime ? HttpDate.format(value) : '$value';
}
