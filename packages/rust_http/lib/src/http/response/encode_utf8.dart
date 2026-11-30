import 'dart:convert';
import 'dart:typed_data';

/// [text] as UTF-8, like `utf8.encode`.
///
/// ASCII text, which most bodies are, is copied a code unit at a time,
/// in about half the time `utf8.encode` takes. The first non-ASCII code
/// unit hands the whole text to `utf8.encode`.
Uint8List encodeUtf8(String text) {
  final out = Uint8List(text.length);
  for (var i = 0; i < text.length; i++) {
    final unit = text.codeUnitAt(i);
    if (unit > 0x7f) return utf8.encode(text);
    out[i] = unit;
  }
  return out;
}
