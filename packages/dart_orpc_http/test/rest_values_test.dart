import 'dart:convert';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:test/test.dart';

enum _Status { active, archived }

void main() {
  group('Given the scalar codecs', () {
    test('When valid text is parsed Then it becomes the Dart value', () {
      expect(RestValueCodec.string.parse('text'), 'text');
      expect(RestValueCodec.integer.parse('42'), 42);
      expect(RestValueCodec.number.parse('4.5'), 4.5);
      for (final text in ['true', 'TRUE', '1']) {
        expect(RestValueCodec.boolean.parse(text), isTrue, reason: text);
      }
      for (final text in ['false', 'False', '0']) {
        expect(RestValueCodec.boolean.parse(text), isFalse, reason: text);
      }
    });

    test('When invalid text is parsed Then the result is null', () {
      expect(RestValueCodec.integer.parse('4.5'), isNull);
      expect(RestValueCodec.number.parse('x'), isNull);
      expect(RestValueCodec.boolean.parse('yes'), isNull);
    });
  });

  group('Given the integer codec', () {
    for (final (text, value) in [
      ('0', 0),
      ('-7', -7),
      ('007', 7),
      ('9223372036854775807', 9223372036854775807),
      ('-9223372036854775808', -9223372036854775808),
    ]) {
      test('When "$text" is parsed Then it is $value', () {
        expect(RestValueCodec.integer.parse(text), value);
      });
    }

    for (final text in [
      '',
      '-',
      '+42',
      '0x1F',
      '-0x1F',
      ' 42',
      '42\n',
      '1e3',
      '4.0',
      '1_000',
      '\u0664\u0662',
      '9223372036854775808',
      '-9223372036854775809',
    ]) {
      test('When ${jsonEncode(text)} is parsed Then the result is null', () {
        expect(RestValueCodec.integer.parse(text), isNull);
      });
    }
  });

  group('Given the number codec', () {
    for (final (text, value) in [
      ('0', 0.0),
      ('7', 7.0),
      ('-4.5', -4.5),
      ('1e3', 1000.0),
      ('2.5E-1', 0.25),
      ('1e+2', 100.0),
    ]) {
      test('When "$text" is parsed Then it is $value', () {
        expect(RestValueCodec.number.parse(text), value);
      });
    }

    for (final text in [
      '',
      'NaN',
      'Infinity',
      '-Infinity',
      '1e999',
      '-1e999',
      '+1.5',
      '.5',
      '5.',
      '01',
      '1e',
      '0x1F',
      ' 1.5',
      '1.5\n',
    ]) {
      test('When ${jsonEncode(text)} is parsed Then the result is null', () {
        expect(RestValueCodec.number.parse(text), isNull);
      });
    }
  });

  group('Given lookupRestQueryParameter', () {
    String? lookup(RpcHttpRequest request, {String? inputKey}) =>
        lookupRestQueryParameter(
          request,
          'limit',
          route: 'GET /items',
          inputKey: inputKey,
        );

    RpcHttpRequest requestWith(List<String> values) => RpcHttpRequest(
      method: 'GET',
      path: '/items',
      queryParameters: {'limit': values.last},
      queryParametersAll: {'limit': values},
    );

    test('When the parameter is sent once Then its value is returned', () {
      expect(lookup(requestWith(['1'])), '1');
    });

    test('When the parameter is not sent Then the result is null', () {
      expect(
        lookup(const RpcHttpRequest(method: 'GET', path: '/items')),
        isNull,
      );
    });

    test('When only queryParameters is set Then its value is returned', () {
      expect(
        lookup(
          const RpcHttpRequest(
            method: 'GET',
            path: '/items',
            queryParameters: {'limit': '1'},
          ),
        ),
        '1',
      );
    });

    test('When the parameter is repeated Then it is an invalidType issue', () {
      expect(
        _issueOf(() => lookup(requestWith(['1', '1']))),
        _issue(
          ['limit'],
          'invalidType',
          'query parameter "limit" for "GET /items" must be sent only once.',
        ),
      );
    });

    test('When it fills a DTO field Then the issue path is its key', () {
      final issue = _issueOf(
        () => lookup(requestWith(['1', '2']), inputKey: 'pageSize'),
      );

      expect(issue.path, ['pageSize']);
    });
  });

  group('Given the date-time codecs', () {
    test('When UTC text is parsed Then dateTime returns the instant', () {
      expect(
        RestValueCodec.dateTime.parse('2026-01-31T09:30:00Z'),
        DateTime.utc(2026, 1, 31, 9, 30),
      );
    });

    test('When text has an offset Then dateTime applies it', () {
      expect(
        RestValueCodec.dateTime.parse('2026-01-31T11:30:00.25+02:00'),
        DateTime.utc(2026, 1, 31, 9, 30, 0, 250),
      );
      expect(
        RestValueCodec.dateTime.parse('2026-01-31T04:00:00-05:30'),
        DateTime.utc(2026, 1, 31, 9, 30),
      );
    });

    test('When valid text is parsed Then dateTimeText keeps the text', () {
      expect(
        RestValueCodec.dateTimeText.parse('2026-01-31T09:30:00.5+02:00'),
        '2026-01-31T09:30:00.5+02:00',
      );
    });

    test('When t and z are lowercase Then both codecs accept them', () {
      expect(
        RestValueCodec.dateTime.parse('2026-01-31t09:30:00z'),
        DateTime.utc(2026, 1, 31, 9, 30),
      );
      expect(
        RestValueCodec.dateTimeText.parse('2026-01-31t09:30:00z'),
        '2026-01-31T09:30:00Z',
      );
    });

    for (final text in [
      'yesterday',
      '2026-01-31',
      '20260131',
      '20260131T093000Z',
      '2026-01-31 09:30',
      '2026-01-31 09:30:00Z',
      '2026-01-31T09:30:00',
      '2026-01-31T09:30Z',
      '2026-01-31T09:30:00+0200',
      '2026-01-31T09:30:00+02',
      '+2026-01-31T09:30:00Z',
      ' 2026-01-31T09:30:00Z',
      '2026-01-31T09:30:00.Z',
      '2026-13-01T09:30:00Z',
      '2026-02-29T09:30:00Z',
      '2026-01-00T09:30:00Z',
      '2026-01-31T24:00:00Z',
      '2026-01-31T09:60:00Z',
      '2026-01-31T09:30:60Z',
      '2026-01-31T09:30:00+24:00',
      '2026-01-31T09:30:00+02:60',
    ]) {
      test('When the text is "$text" Then both return null', () {
        expect(RestValueCodec.dateTime.parse(text), isNull);
        expect(RestValueCodec.dateTimeText.parse(text), isNull);
      });
    }

    test('When the year is a leap year Then February 29 is valid', () {
      expect(
        RestValueCodec.dateTime.parse('2028-02-29T00:00:00Z'),
        DateTime.utc(2028, 2, 29),
      );
    });
  });

  group('Given a oneOf codec', () {
    const codec = RestValueCodec.oneOf({
      'active': _Status.active,
      'archived': _Status.archived,
    });

    test('When a listed value is parsed Then it maps to its entry', () {
      expect(codec.parse('archived'), _Status.archived);
    });

    test('When another value is parsed Then the result is null', () {
      expect(codec.parse('Active'), isNull);
    });

    test('When it describes a valid value Then it lists the choices', () {
      expect(codec.expected, 'one of: active, archived');
    });
  });

  group('Given decodeRestValue', () {
    test('When the value is valid Then it is decoded', () {
      expect(_decode('7', RestValueCodec.integer), 7);
    });

    test('When the value is missing Then it is a required issue', () {
      expect(
        _issueOf(() => _decode(null, RestValueCodec.integer)),
        _issue(
          ['limit'],
          'required',
          'Missing required query parameter "limit" for "GET /items".',
        ),
      );
    });

    test('When the value is invalid Then the issue says what is expected', () {
      expect(
        _issueOf(() => _decode('soon', RestValueCodec.dateTime)),
        _issue(
          ['limit'],
          'invalidType',
          'query parameter "limit" for "GET /items" must be an RFC 3339 '
              'date-time with an offset, such as 2026-01-31T09:30:00Z.',
        ),
      );
    });

    test('When the value fills a DTO field Then the issue path is its key', () {
      final issue = _issueOf(
        () => decodeRestValue(
          rawValue: 'x',
          codec: RestValueCodec.integer,
          source: 'path parameter',
          name: 'todoId',
          inputKey: 'id',
          route: 'GET /todos/:todoId',
        ),
      );

      expect(issue.path, ['id']);
    });
  });

  group('Given decodeOptionalRestValue', () {
    test('When the value is missing Then the result is null', () {
      expect(
        decodeOptionalRestValue(
          rawValue: null,
          codec: RestValueCodec.integer,
          source: 'query parameter',
          name: 'limit',
          route: 'GET /items',
        ),
        isNull,
      );
    });

    test('When the value is invalid Then it still fails', () {
      expect(
        _issueOf(
          () => decodeOptionalRestValue(
            rawValue: 'x',
            codec: RestValueCodec.integer,
            source: 'query parameter',
            name: 'limit',
            route: 'GET /items',
          ),
        ).code,
        'invalidType',
      );
    });
  });

  group('Given decodeRestValues', () {
    test('When every value is valid Then they are decoded in order', () {
      final values = _decodeAll(['2', '1', '2'], RestValueCodec.integer);

      expect(values, [2, 1, 2]);
      expect(() => values.add(3), throwsUnsupportedError);
    });

    test(
      'When the parameter is sent with no values Then the list is empty',
      () {
        expect(_decodeAll(const [], RestValueCodec.integer), isEmpty);
      },
    );

    test('When the parameter is not sent Then it is a required issue', () {
      expect(
        _issueOf(() => _decodeAll(null, RestValueCodec.integer)),
        _issue(
          ['tag'],
          'required',
          'Missing required query parameter "tag" for "GET /items".',
        ),
      );
    });

    test('When one value is invalid Then the issue path has its index', () {
      expect(
        _issueOf(() => _decodeAll(['1', 'x'], RestValueCodec.integer)),
        _issue(
          ['tag', 1],
          'invalidType',
          'query parameter "tag" for "GET /items" must be a valid int.',
        ),
      );
    });
  });

  group('Given decodeOptionalRestValues', () {
    test('When the parameter is not sent Then the result is null', () {
      expect(
        decodeOptionalRestValues(
          rawValues: null,
          codec: RestValueCodec.string,
          source: 'query parameter',
          name: 'tag',
          route: 'GET /items',
        ),
        isNull,
      );
    });
  });
}

T _decode<T extends Object>(String? rawValue, RestValueCodec<T> codec) =>
    decodeRestValue(
      rawValue: rawValue,
      codec: codec,
      source: 'query parameter',
      name: 'limit',
      route: 'GET /items',
    );

List<T> _decodeAll<T extends Object>(
  List<String>? rawValues,
  RestValueCodec<T> codec,
) => decodeRestValues(
  rawValues: rawValues,
  codec: codec,
  source: 'query parameter',
  name: 'tag',
  route: 'GET /items',
);

RpcValidationIssue _issue(List<Object> path, String code, String message) =>
    RpcValidationIssue(path: path, code: code, message: message);

/// The single issue of the `BAD_REQUEST` [decode] throws.
RpcValidationIssue _issueOf(Object? Function() decode) {
  try {
    decode();
  } on RpcException catch (error) {
    expect(error.code, RpcErrorCode.badRequest);
    final issues = parseRpcValidationIssues(error.details);
    expect(issues, hasLength(1));
    expect(issues.single.message, error.message);
    return issues.single;
  }
  fail('Expected a BAD_REQUEST.');
}
