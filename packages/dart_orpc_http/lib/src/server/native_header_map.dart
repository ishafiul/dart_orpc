import 'dart:collection';
import 'dart:io';

/// A native request's headers as a map of lowercase names to values
/// (several joined with `,`), copied on first use: most requests read none.
final class NativeHeaderMap extends MapBase<String, String> {
  NativeHeaderMap(this._headers);

  final HttpHeaders _headers;

  late final Map<String, String> _map = () {
    final map = <String, String>{};
    _headers.forEach((key, values) {
      if (values.isNotEmpty) {
        // Transports send lowercase names; toLowerCase returns the same
        // string then, and keeps the lowercaseNames promise if one doesn't.
        map[key.toLowerCase()] = values.length == 1
            ? values.single
            : values.join(',');
      }
    });
    return map;
  }();

  @override
  String? operator [](Object? key) => _map[key];

  @override
  bool containsKey(Object? key) => _map.containsKey(key);

  @override
  int get length => _map.length;

  @override
  bool get isEmpty => _map.isEmpty;

  @override
  bool get isNotEmpty => _map.isNotEmpty;

  @override
  Iterable<String> get keys => _map.keys;

  @override
  Iterable<MapEntry<String, String>> get entries => _map.entries;

  @override
  void forEach(void Function(String key, String value) action) =>
      _map.forEach(action);

  @override
  void operator []=(String key, String value) =>
      throw UnsupportedError('Request headers are read-only.');

  @override
  String? remove(Object? key) =>
      throw UnsupportedError('Request headers are read-only.');

  @override
  void clear() => throw UnsupportedError('Request headers are read-only.');
}
