import 'dart:typed_data';

/// An uploaded file: a DTO field type for procedure inputs.
///
/// JSON cannot carry bytes, so an input that contains files travels as
/// `multipart/form-data`: a `json` part holds the input with `null` in place
/// of each file, and every file is a part named by the JSON Pointer
/// (RFC 6901) of its position, such as `/avatar` or `/attachments/0`. The
/// HTTP adapter puts each [RpcFile] back at its pointer before the input is
/// decoded, so a DTO declares the field like any other:
///
/// ```dart
/// final class UploadAvatarDto {
///   const UploadAvatarDto({required this.userId, required this.avatar});
///   final String userId;
///   final RpcFile avatar;
/// }
/// ```
///
/// [fromJson] and [toJson] pass the instance through unchanged, which lets
/// `json_serializable` and `freezed` code handle the field without
/// converters.
final class RpcFile {
  RpcFile({
    required this.filename,
    required List<int> bytes,
    this.contentType = defaultContentType,
  }) : bytes = Uint8List.fromList(bytes).asUnmodifiableView();

  /// Accepts only an [RpcFile] that multipart decoding placed in the input.
  factory RpcFile.fromJson(Object? json) => switch (json) {
    final RpcFile file => file,
    _ => throw FormatException(
      'Expected an uploaded file, got ${json.runtimeType}. Files are sent as '
      'multipart/form-data parts.',
    ),
  };

  static const defaultContentType = 'application/octet-stream';

  /// The client's filename. It is untrusted: never use it as a path.
  final String filename;

  /// The declared media type, which the client chose and may misstate.
  final String contentType;

  final Uint8List bytes;

  int get length => bytes.length;

  /// This file, kept in the JSON tree so the transport can send it as a part.
  RpcFile toJson() => this;

  @override
  String toString() => 'RpcFile($filename, $contentType, $length bytes)';
}

/// The files in [json], a JSON tree that may hold [RpcFile]s, by JSON
/// Pointer, with [json] rewritten to hold `null` in their place.
///
/// Returns `null` files when [json] holds none, so callers can keep sending
/// plain JSON.
({Object? json, Map<String, RpcFile>? files}) extractRpcFiles(Object? json) {
  if (!_containsFile(json)) return (json: json, files: null);
  final files = <String, RpcFile>{};
  Object? walk(Object? value, String pointer) {
    switch (value) {
      case final RpcFile file:
        files[pointer] = file;
        return null;
      case final Map<String, Object?> map:
        return {
          for (final MapEntry(:key, :value) in map.entries)
            key: walk(value, '$pointer/${_escapePointerToken(key)}'),
        };
      case final List<Object?> list:
        return [
          for (var i = 0; i < list.length; i++) walk(list[i], '$pointer/$i'),
        ];
      default:
        return value;
    }
  }

  return (json: walk(json, ''), files: files);
}

/// Whether [json] holds an [RpcFile], checked without copying, since most
/// inputs hold none.
bool _containsFile(Object? json) => switch (json) {
  RpcFile() => true,
  final Map<String, Object?> map => map.values.any(_containsFile),
  final List<Object?> list => list.any(_containsFile),
  _ => false,
};

/// [json] with each file of [files] set at its JSON Pointer.
///
/// Every pointer must name an existing `null` member or list element, so a
/// client cannot create keys or replace data with a file; otherwise this
/// throws a [FormatException].
Object? insertRpcFiles(Object? json, Map<String, RpcFile> files) {
  if (files.isEmpty) return json;
  if (files.containsKey('')) {
    if (json != null || files.length > 1) {
      throw const FormatException('A file at the root must be the only part.');
    }
    return files[''];
  }
  for (final MapEntry(key: pointer, value: file) in files.entries) {
    final tokens = _pointerTokens(pointer);
    Object? parent = json;
    for (final token in tokens.take(tokens.length - 1)) {
      parent = _child(parent, token, pointer);
    }
    final last = tokens.last;
    switch (parent) {
      case final Map<String, Object?> map
          when map.containsKey(last) && map[last] == null:
        map[last] = file;
      case final List<Object?> list:
        final index = _index(last, list, pointer);
        if (list[index] != null) _invalidPointer(pointer);
        list[index] = file;
      default:
        _invalidPointer(pointer);
    }
  }
  return json;
}

Object? _child(Object? parent, String token, String pointer) =>
    switch (parent) {
      final Map<String, Object?> map when map.containsKey(token) => map[token],
      final List<Object?> list => list[_index(token, list, pointer)],
      _ => _invalidPointer(pointer),
    };

int _index(String token, List<Object?> list, String pointer) {
  final index = _arrayIndex.hasMatch(token) ? int.parse(token) : -1;
  if (index < 0 || index >= list.length) _invalidPointer(pointer);
  return index;
}

List<String> _pointerTokens(String pointer) {
  if (!pointer.startsWith('/')) _invalidPointer(pointer);
  return [
    for (final token in pointer.substring(1).split('/'))
      token.replaceAll('~1', '/').replaceAll('~0', '~'),
  ];
}

String _escapePointerToken(String token) =>
    token.replaceAll('~', '~0').replaceAll('/', '~1');

Never _invalidPointer(String pointer) => throw FormatException(
  'File part "$pointer" does not point at a null value in the JSON part.',
);

final _arrayIndex = RegExp(r'^(0|[1-9][0-9]*)$');
