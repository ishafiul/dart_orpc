import 'package:dart_orpc_http/src/media_type.dart';
import 'package:test/test.dart';

void main() {
  group('Given a Content-Type header checked for JSON', () {
    for (final header in [
      'application/json',
      'Application/JSON',
      'application/json; charset=utf-8',
      'application/json;charset=utf-8',
      'application/merge-patch+json',
      'application/vnd.api+JSON; charset=utf-8',
      '  application/json  ',
      '\tapplication/json\t; charset=utf-8',
    ]) {
      test('When it is "$header" then it is JSON', () {
        expect(isJsonMediaType(header), isTrue);
        expect(isMultipartMediaType(header), isFalse);
      });
    }

    for (final header in [
      null,
      '',
      ' ',
      ';',
      'text/plain',
      'application/jsonx',
      'application/json-patch',
      'json',
      '+json',
      'application/x-www-form-urlencoded',
      'multipart/form-data; boundary=x',
      'text/plain; type=application/json',
    ]) {
      test('When it is ${header == null ? 'absent' : '"$header"'} '
          'then it is not JSON', () {
        expect(isJsonMediaType(header), isFalse);
      });
    }
  });

  group('Given a Content-Type header checked for multipart', () {
    for (final header in [
      'multipart/form-data',
      'multipart/form-data; boundary=abc',
      'Multipart/Form-Data;boundary=abc',
      ' \tmultipart/form-data ; boundary=abc',
    ]) {
      test('When it is "$header" then it is multipart', () {
        expect(isMultipartMediaType(header), isTrue);
        expect(isJsonMediaType(header), isFalse);
      });
    }

    for (final header in [
      null,
      '',
      'multipart/mixed; boundary=abc',
      'multipart/form-datax',
      'application/json',
    ]) {
      test('When it is ${header == null ? 'absent' : '"$header"'} '
          'then it is not multipart', () {
        expect(isMultipartMediaType(header), isFalse);
      });
    }
  });

  group('Given a header token compared ignoring case', () {
    for (final (value, expected) in [
      ('cross-site', true),
      ('Cross-Site', true),
      (' CROSS-SITE\t', true),
      ('cross-sitex', false),
      ('cross', false),
      ('', false),
    ]) {
      test('When it is "$value" then it is '
          '${expected ? '' : 'not '}cross-site', () {
        expect(equalsTokenIgnoringCase(value, 'cross-site'), expected);
      });
    }
  });
}
