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

  group('Given the date-time codecs', () {
    test('When ISO 8601 text is parsed Then dateTime returns the instant', () {
      expect(
        RestValueCodec.dateTime.parse('2026-01-31T09:30:00Z'),
        DateTime.utc(2026, 1, 31, 9, 30),
      );
    });

    test('When ISO 8601 text is parsed Then dateTimeText keeps the text', () {
      expect(
        RestValueCodec.dateTimeText.parse('2026-01-31T09:30:00Z'),
        '2026-01-31T09:30:00Z',
      );
    });

    test('When the text is not a date Then both return null', () {
      expect(RestValueCodec.dateTime.parse('yesterday'), isNull);
      expect(RestValueCodec.dateTimeText.parse('yesterday'), isNull);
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
          'query parameter "limit" for "GET /items" must be an ISO 8601 '
              'date-time.',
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
