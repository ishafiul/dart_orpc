import 'dart:convert';

import 'package:rust_http/src/http/response/encode_utf8.dart';
import 'package:test/test.dart';

void main() {
  test('gives the bytes utf8.encode gives', () {
    for (final text in <String>[
      '',
      'Hello, World!',
      '{"a":[1,2,3]}',
      'café',
      'ascii first, then \u{1F600}',
      'ÿĀ￿',
      '\u{10ffff}',
      'a\ud800b', // a lone surrogate
    ]) {
      expect(encodeUtf8(text), utf8.encode(text), reason: text);
    }
  });
}
