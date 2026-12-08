import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:rust_http/src/http/headers/header_names.dart';
import 'package:rust_http/src/http/headers/request_headers.dart';
import 'package:rust_http/src/http/headers/response_headers.dart';
import 'package:test/test.dart';

void main() {
  test('request headers: one name is read from the raw bytes', () {
    final RequestHeaders h = RequestHeaders(
      _raw(<List<String>>[
        <String>['x-test-long', 'no'],
        <String>['x-test', 'a'],
        <String>['accept', '*/*'],
        <String>['x-test', 'b'],
        <String>['content-type', 'application/json; charset=utf-8'],
      ]),
      http10: false,
    );
    expect(h['x-test'], <String>['a', 'b']);
    expect(h['X-Test-Long'], <String>['no']);
    expect(h['x'], isNull);
    expect(h.value('missing'), isNull);
    expect(h.contentType?.mimeType, 'application/json');
    expect(identical(h.contentType, h.contentType), isTrue);
    expect(h.persistentConnection, isTrue);
    final List<String> names = <String>[];
    h.forEach((String name, List<String> values) => names.add(name));
    expect(names, <String>['x-test-long', 'x-test', 'accept', 'content-type']);
  });

  test('many lookups and a detach give the same values', () {
    final Uint8List raw = _raw(<List<String>>[
      <String>['a', '1'],
      <String>['b', '2'],
      <String>['c', '3'],
      <String>['d', '4'],
      <String>['e', '5'],
      <String>['f', '6'],
    ]);
    final RequestHeaders h = RequestHeaders(raw, http10: false);
    // the first lookups scan the raw bytes, later ones use the map
    expect(h.value('a'), '1');
    expect(h.value('x'), isNull);
    expect(h.value('b'), '2');
    h.detach();
    // the headers keep their own copy: the batch bytes may change
    raw.fillRange(0, raw.length, 0);
    expect(h.value('c'), '3');
    for (String name in <String>['d', 'e', 'f', 'a']) {
      expect(h[name]?.single, isNotNull);
    }
    expect(h.value('f'), '6');
    expect(h.value('y'), isNull);
  });

  test('decoded headers keep order, repeats and uncommon names', () {
    final RequestHeaders h = RequestHeaders(
      _raw(<List<String>>[
        <String>['user-agent', 'ua'],
        <String>['x-custom', '1'],
        <String>['cookie', 'a=1'],
        <String>['x-custom', '2'],
        <String>['cookie', 'b=2'],
      ]),
      http10: false,
    );
    // forEach decodes the block.
    final List<String> seen = <String>[];
    h.forEach((String name, List<String> values) {
      seen.add('$name=${values.join('|')}');
    });
    expect(seen, <String>['user-agent=ua', 'x-custom=1|2', 'cookie=a=1|b=2']);
    // Names built at run time are equal but not identical to the
    // decoded ones.
    String fresh(String name) => String.fromCharCodes(name.codeUnits);
    expect(h[fresh('cookie')], <String>['a=1', 'b=2']);
    expect(h[fresh('X-Custom')], <String>['1', '2']);
    expect(h.value(fresh('user-agent')), 'ua');
    expect(h[fresh('accept')], isNull);
  });

  test('known names match the Rust list, in order', () {
    final String rust = File('native/src/protocol/header_names.rs')
        .readAsStringSync();
    final String list = rust.substring(
      rust.indexOf('pub const NAMES'),
      rust.indexOf('];', rust.indexOf('pub const NAMES')),
    );
    final List<String> names = RegExp(r'"([^"]+)"')
        .allMatches(list)
        .map((Match m) => m[1]!)
        .toList();
    expect(names, HeaderNames.names);
  });

  test('known and other names mix in one block', () {
    final RequestHeaders h = RequestHeaders(
      _raw(<List<String>>[
        <String>['host', 'example.com'],
        <String>['x-host', 'other'],
        <String>['cookie', 'a=1'],
        <String>['cookie', 'b=2'],
      ]),
      http10: false,
    );
    expect(h.value('host'), 'example.com');
    expect(h['X-Host'], <String>['other']);
    expect(h['cookie'], <String>['a=1', 'b=2']);
    final List<String> names = <String>[];
    h.forEach((String name, List<String> values) => names.add(name));
    expect(names, <String>['host', 'x-host', 'cookie']);
  });

  test('content-length accepts an int, a string or a list', () {
    final ResponseHeaders h = ResponseHeaders(ResponseHeaders.empty());
    h.set(HttpHeaders.contentLengthHeader, 3);
    expect(h.contentLength, 3);
    h.set(HttpHeaders.contentLengthHeader, '17');
    expect(h.contentLength, 17);
    // shelf_io sets every header from a List<String>
    h.set(HttpHeaders.contentLengthHeader, <String>['42']);
    expect(h.contentLength, 42);
    h.add(HttpHeaders.contentLengthHeader, <Object>[7]);
    expect(h.contentLength, 7);
    expect(h[HttpHeaders.contentLengthHeader], <String>['7']);
    expect(
      () => h.set(HttpHeaders.contentLengthHeader, <String>['x']),
      throwsFormatException,
    );
  });

  test('a line break in a content type is refused', () {
    final ResponseHeaders h = ResponseHeaders(ResponseHeaders.empty());
    for (ContentType bad in <ContentType>[
      ContentType('text', 'html\r\nx-injected: yes'),
      ContentType(
        'text',
        'html',
        parameters: <String, String?>{'a': 'b\r\nx-injected: yes'},
      ),
    ]) {
      expect(() => h.contentType = bad, throwsFormatException);
      expect(h.value(HttpHeaders.contentTypeHeader), isNull);
    }
    h.contentType = ContentType.json;
    expect(h.value(HttpHeaders.contentTypeHeader), ContentType.json.toString());
  });

  test('response content type is kept without a parse', () {
    final ResponseHeaders h = ResponseHeaders(ResponseHeaders.empty());
    h.contentType = ContentType.json;
    expect(h.value(HttpHeaders.contentTypeHeader), ContentType.json.toString());
    expect(identical(h.contentType, ContentType.json), isTrue);
    h.set(HttpHeaders.contentTypeHeader, 'text/html');
    expect(h.contentType?.mimeType, 'text/html');
  });

  test('defaults plus one content type stay shared until a change', () {
    final ResponseHeaders defaults = ResponseHeaders.empty()
      ..set(HttpHeaders.contentTypeHeader, 'text/plain')
      ..set('x-a', '1');
    final ResponseHeaders h = ResponseHeaders(defaults);
    h.contentType = ContentType.json;
    expect(h.isShared, isFalse);
    expect(h.keepsDefaults, isTrue);
    expect(h.sharedTypeText, ContentType.json.toString());
    expect(h.value(HttpHeaders.contentTypeHeader), ContentType.json.toString());
    h.set('x-a', '2');
    expect(h.keepsDefaults, isFalse);
    expect(h.sharedTypeText, isNull);
    final Map<String, List<String>> all = <String, List<String>>{};
    h.forEach((String name, List<String> values) => all[name] = values);
    expect(all, <String, List<String>>{
      'content-type': <String>[ContentType.json.toString()],
      'x-a': <String>['2'],
    });
    // the defaults did not change
    expect(defaults.value(HttpHeaders.contentTypeHeader), 'text/plain');
    expect(defaults.value('x-a'), '1');
  });

  test('a content type string and new headers keep the defaults shared', () {
    final ResponseHeaders defaults = ResponseHeaders.empty()..set('x-a', '1');
    final ResponseHeaders h = ResponseHeaders(defaults)
      ..set('Content-Type', 'application/json')
      ..set('x-id', 'abc')
      ..add('x-list', '1')
      ..add('x-list', '2');
    expect(h.keepsDefaults, isTrue);
    expect(h.isShared, isFalse);
    expect(h.sharedTypeText, 'application/json');
    expect(h.contentType?.mimeType, 'application/json');
    expect(h.value('x-id'), 'abc');
    expect(h['x-list'], <String>['1', '2']);
    expect(h.value('x-a'), '1');
    final List<String> extra = <String>[];
    h.forEachExtraLine(
      (String name, String value) => extra.add('$name: $value'),
    );
    expect(extra, <String>['x-id: abc', 'x-list: 1', 'x-list: 2']);

    h
      ..remove('x-list', '1')
      ..removeAll('x-id')
      ..persistentConnection = true;
    expect(h.keepsDefaults, isTrue);
    expect(h['x-list'], <String>['2']);
    expect(h.value('x-id'), isNull);

    h.removeAll(HttpHeaders.contentTypeHeader);
    expect(h.sharedTypeText, isNull);
    expect(h.value(HttpHeaders.contentTypeHeader), isNull);
    expect(defaults['x-id'], isNull);
    expect(defaults['x-list'], isNull);
  });

  test('changing a default copies the content type and new headers', () {
    final ResponseHeaders defaults = ResponseHeaders.empty()..set('x-a', '1');
    final ResponseHeaders h = ResponseHeaders(defaults)
      ..set(HttpHeaders.contentTypeHeader, 'application/json')
      ..set('x-id', 'abc')
      ..removeAll('x-a');
    expect(h.keepsDefaults, isFalse);
    final Map<String, List<String>> all = <String, List<String>>{};
    h.forEach((String name, List<String> values) => all[name] = values);
    expect(all, <String, List<String>>{
      'content-type': <String>['application/json'],
      'x-id': <String>['abc'],
    });
    expect(defaults.value('x-a'), '1');
  });

  test('response header values with a line break are refused', () {
    final ResponseHeaders h = ResponseHeaders(ResponseHeaders.empty());
    for (String value in <String>[
      'a\nset-cookie: x=1',
      'a\r\nset-cookie: x=1',
      'a\u010Aset-cookie: x=1',
      'a\u0000',
    ]) {
      expect(() => h.set('x-id', value), throwsFormatException);
      expect(() => h.add('x-id', <String>['ok', value]), throwsFormatException);
    }
    for (String name in <String>['a b', 'a:b', 'a\nb', 'é']) {
      expect(() => h.set(name, 'v'), throwsFormatException);
    }
    h.set('x-id', 'a\tb ~!');
    expect(h.value('x-id'), 'a\tb ~!');
  });

  test('a bad value keeps the old header', () {
    final ResponseHeaders h = ResponseHeaders(ResponseHeaders.empty());
    h.set('x-id', 'old');
    expect(() => h.set('x-id', 'a\nb'), throwsFormatException);
    expect(() => h.set('x-id', <String>['ok', 'a\nb']), throwsFormatException);
    expect(() => h.add('x-id', <String>['ok', 'a\nb']), throwsFormatException);
    expect(h['x-id'], <String>['old']);
  });
}

/// the header block like Rust writes it: a known name as its id
Uint8List _raw(List<List<String>> headers) {
  final BytesBuilder b = BytesBuilder();
  for (List<String> h in headers) {
    final List<int> value = latin1.encode(h[1]);
    final int id = HeaderNames.idOf(h[0]);
    if (id >= 0) {
      final int field = HeaderNames.known | id;
      b.add(<int>[field & 0xff, field >> 8, value.length, 0, ...value]);
      continue;
    }
    final List<int> name = latin1.encode(h[0]);
    b.add(<int>[name.length, 0, value.length, 0, ...name, ...value]);
  }
  return b.takeBytes();
}
