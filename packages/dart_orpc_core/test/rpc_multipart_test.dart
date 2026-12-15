import 'dart:convert';
import 'dart:math';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:test/test.dart';

const _boundary = 'XyZ';
const _contentType = 'multipart/form-data; boundary=$_boundary';

List<int> _body(List<String> parts, {String preamble = ''}) => utf8.encode(
  '$preamble${[for (final part in parts) '--$_boundary\r\n$part\r\n'].join()}'
  '--$_boundary--\r\n',
);

const _jsonPart =
    'Content-Disposition: form-data; name="json"\r\n\r\n{"id":1,"file":null}';
const _filePart =
    'Content-Disposition: form-data; name="/file"; filename="a \\"b\\".txt"\r\n'
    'Content-Type: text/plain\r\n\r\nhello';

void main() {
  group('Given a JSON document with files', () {
    test(
      'When it is encoded and decoded Then the files return to their places',
      () {
        final file = RpcFile(
          filename: 'my "photo".png',
          bytes: [0, 13, 10, 45, 45, 255],
          contentType: 'image/png',
        );
        final extracted = extractRpcFiles({
          'id': 1,
          'files': [file],
        });

        final encoded = RpcMultipart.encode(
          extracted.json,
          extracted.files!,
          random: Random(1),
        );
        final decoded =
            RpcMultipart.decode(encoded.contentType, encoded.body)!
                as Map<String, Object?>;

        expect(
          encoded.contentType,
          startsWith('multipart/form-data; boundary=dart-orpc-'),
        );
        expect(decoded['id'], 1);
        final restored =
            (decoded['files']! as List<Object?>).single! as RpcFile;
        expect(restored.filename, 'my "photo".png');
        expect(restored.contentType, 'image/png');
        expect(restored.bytes, file.bytes);
      },
    );
  });

  group('Given a hand-written multipart body', () {
    test(
      'When it has a preamble, quoted parameters and a file Then it decodes',
      () {
        final decoded =
            RpcMultipart.decode(
                  'Multipart/Form-Data; boundary="$_boundary"',
                  _body([_jsonPart, _filePart], preamble: 'ignored\r\n'),
                )!
                as Map<String, Object?>;

        final file = decoded['file']! as RpcFile;
        expect(decoded['id'], 1);
        expect(file.filename, 'a "b".txt');
        expect(file.contentType, 'text/plain');
        expect(utf8.decode(file.bytes), 'hello');
      },
    );

    test('When a file part has no Content-Type Then it is octet-stream', () {
      final decoded =
          RpcMultipart.decode(
                _contentType,
                _body([
                  _jsonPart,
                  'Content-Disposition: form-data; name="/file"; filename="x"\r\n\r\n!',
                ]),
              )!
              as Map<String, Object?>;

      expect(
        (decoded['file']! as RpcFile).contentType,
        RpcFile.defaultContentType,
      );
    });
  });

  group('Given an invalid multipart body', () {
    for (final (name, contentType, body) in [
      ('no boundary parameter', 'multipart/form-data', _body([_jsonPart])),
      ('another media type', 'application/json', _body([_jsonPart])),
      ('no json part', _contentType, _body([_filePart])),
      ('two json parts', _contentType, _body([_jsonPart, _jsonPart])),
      (
        'a repeated file',
        _contentType,
        _body([_jsonPart, _filePart, _filePart]),
      ),
      (
        'a non-file field',
        _contentType,
        _body([
          _jsonPart,
          'Content-Disposition: form-data; name="title"\r\n\r\nx',
        ]),
      ),
      (
        'a part without a disposition',
        _contentType,
        _body(['Content-Type: text/plain\r\n\r\nx']),
      ),
      ('a part without headers', _contentType, _body(['\r\nx'])),
      (
        'a body cut inside a part',
        _contentType,
        utf8.encode('--$_boundary\r\n$_jsonPart'),
      ),
      ('no delimiter at all', _contentType, utf8.encode('hello')),
      (
        'invalid JSON',
        _contentType,
        _body(['Content-Disposition: form-data; name="json"\r\n\r\n{']),
      ),
      (
        'a file for a missing key',
        _contentType,
        _body([
          'Content-Disposition: form-data; name="json"\r\n\r\n{}',
          _filePart,
        ]),
      ),
    ]) {
      test('When it has $name Then decoding throws a FormatException', () {
        expect(
          () => RpcMultipart.decode(contentType, body),
          throwsFormatException,
        );
      });
    }

    test('When it has more parts than allowed Then decoding throws', () {
      expect(
        () => RpcMultipart.decode(
          _contentType,
          _body([_jsonPart, _filePart]),
          maxParts: 1,
        ),
        throwsA(
          isFormatException.having(
            (e) => e.message,
            'message',
            contains('more than 1 parts'),
          ),
        ),
      );
    });
  });

  test(
    'Given content types When matched Then only multipart form data matches',
    () {
      expect(RpcMultipart.matches('multipart/form-data; boundary=a'), isTrue);
      expect(RpcMultipart.matches('application/json'), isFalse);
      expect(RpcMultipart.matches(null), isFalse);
    },
  );
}
