import 'dart:convert';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:test/test.dart';

String _nested(int depth) => '${'[' * depth}${']' * depth}';

void main() {
  group('Given JSON text', () {
    for (final (name, json, isTooDeep) in [
      ('it is at the limit', _nested(maxJsonNestingDepth), false),
      ('it is over the limit', _nested(maxJsonNestingDepth + 1), true),
      (
        'objects are over the limit',
        '${'{"a":' * (maxJsonNestingDepth + 1)}1${'}' * 513}',
        true,
      ),
      ('it never closes', '[' * 100000, true),
      ('many arrays are side by side', '[${'[],' * 2000}[]]', false),
      ('the brackets are in a string', jsonEncode('[' * 2000), false),
      ('a string has escaped quotes', jsonEncode('"${'[' * 2000}'), false),
      (
        'a string ends in an escaped backslash',
        '[${jsonEncode(r'\')},${_nested(maxJsonNestingDepth)}]',
        true,
      ),
    ]) {
      test('When $name Then nested too deep is $isTooDeep', () {
        expect(isJsonNestedTooDeep(utf8.encode(json)), isTooDeep);
        expect(isJsonNestedTooDeep(json.codeUnits), isTooDeep);
      });
    }
  });
}
