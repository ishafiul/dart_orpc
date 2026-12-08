import 'dart:convert';
import 'dart:io';

import 'package:rust_http/src/http/answer_channel.dart';
import 'package:rust_http/src/http/headers/response_headers.dart';
import 'package:rust_http/src/http/response/header_line_encoder.dart';
import 'package:rust_http/src/protocol/outbound_record_writer.dart';
import 'package:rust_http/src/protocol/record_buffer.dart';
import 'package:test/test.dart';

void main() {
  late ResponseHeaders defaults;
  late HeaderLineEncoder encoder;

  setUp(() {
    defaults = ResponseHeaders.empty()
      ..contentType = ContentType.text
      ..set('x-frame-options', 'SAMEORIGIN');
    encoder = HeaderLineEncoder(defaults);
  });

  String lines(ResponseHeaders headers) {
    final writer = OutboundRecordWriter(HeapRecordBuffer());
    encoder.write(writer, _Source(headers));
    return latin1.decode(writer.buffer.bytes.sublist(0, writer.length));
  }

  test('untouched defaults write the default lines', () {
    expect(
      lines(ResponseHeaders(defaults)),
      'content-type: text/plain; charset=utf-8\r\n'
      'x-frame-options: SAMEORIGIN\r\n',
    );
  });

  test('a content type string and new headers follow the defaults', () {
    final headers = ResponseHeaders(defaults)
      ..set(HttpHeaders.contentTypeHeader, 'application/json; charset=utf-8')
      ..set('x-request-id', 'abc');
    expect(headers.keepsDefaults, isTrue);
    const expected =
        'x-frame-options: SAMEORIGIN\r\n'
        'content-type: application/json; charset=utf-8\r\n'
        'x-request-id: abc\r\n';
    expect(lines(headers), expected);
    // The cached bytes for the type are reused for the next answer.
    expect(
      lines(
        ResponseHeaders(defaults)
          ..set(
            HttpHeaders.contentTypeHeader,
            'application/json; charset=utf-8',
          )
          ..set('x-request-id', 'abc'),
      ),
      expected,
    );
  });

  test('a changed default writes every line', () {
    final headers = ResponseHeaders(defaults)
      ..set('x-request-id', 'abc')
      ..set('x-frame-options', 'DENY');
    expect(headers.keepsDefaults, isFalse);
    expect(
      lines(headers),
      'content-type: text/plain; charset=utf-8\r\n'
      'x-frame-options: DENY\r\n'
      'x-request-id: abc\r\n',
    );
  });

  test('a new connection header still closes the connection', () {
    final headers = ResponseHeaders(defaults)..persistentConnection = false;
    expect(headers.keepsDefaults, isTrue);
    final writer = OutboundRecordWriter(HeapRecordBuffer());
    expect(encoder.write(writer, _Source(headers)), isTrue);
  });
}

final class _Source implements AnswerSource {
  _Source(this.headers);

  @override
  final ResponseHeaders headers;

  @override
  int get requestId => 1;

  @override
  String? get acceptEncoding => null;

  @override
  int get statusCode => 200;

  @override
  List<Cookie> get cookies => const [];

  @override
  bool get hasCookies => false;

  @override
  List<int> takeBody() => const [];
}
