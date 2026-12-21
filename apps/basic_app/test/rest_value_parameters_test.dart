import 'dart:convert';
import 'dart:io';

import 'package:basic_app/test_support/search_module.orpc.dart';
import 'package:test/test.dart';

void main() {
  late Uri baseUri;
  late HttpClient client;

  setUpAll(() async {
    final app = await const SearchModule().buildRpcApp();
    final server = await app.listen(
      0,
      hostname: InternetAddress.loopbackIPv4.address,
    );
    addTearDown(() => server.close(gracePeriod: const Duration(seconds: 1)));
    client = HttpClient();
    addTearDown(() => client.close(force: true));
    baseUri = Uri.parse('http://${server.address.address}:${server.port}');
  });

  Future<(int, Object?)> get(String pathAndQuery) async {
    final request = await client.getUrl(baseUri.resolve(pathAndQuery));
    final response = await request.close();
    final body = await utf8.decodeStream(response);
    return (response.statusCode, jsonDecode(body));
  }

  group('Given @QueryParam parameters', () {
    test('When enum, date-time and repeated values are sent Then the handler receives them decoded', () async {
      final (status, body) = await get(
        '/search?status=on_hold&since=2026-01-31T09:30:00Z'
        '&id=3&id=1&tag=a&tag=b',
      );

      expect(status, HttpStatus.ok, reason: '$body');
      expect(body, {
        'ids': [3, 1],
        'tags': ['a', 'b'],
        'status': 'on_hold',
        'since': '2026-01-31T09:30:00.000Z',
      });
    });

    test(
      'When an optional list and date-time are omitted Then they are absent',
      () async {
        final (status, body) = await get('/search?status=open&id=1');

        expect(status, HttpStatus.ok, reason: '$body');
        expect(body, containsPair('tags', isEmpty));
        expect(body, containsPair('since', isNull));
      },
    );

    test(
      'When a date-time has an offset Then the handler receives the instant',
      () async {
        final (status, body) = await get(
          '/search?status=open&id=1&since=2026-01-31T11:30:00%2B02:00',
        );

        expect(status, HttpStatus.ok, reason: '$body');
        expect(body, containsPair('since', '2026-01-31T09:30:00.000Z'));
      },
    );

    for (final since in ['2026-01-31T09:30:00', '2026-01-31', '20260131']) {
      test(
        'When since is "$since" Then it is BAD_REQUEST asking for an offset',
        () async {
          final (status, body) = await get(
            '/search?status=open&id=1&since=$since',
          );

          expect(status, HttpStatus.badRequest);
          expect(
            _issues(body),
            contains(
              containsPair(
                'message',
                'query parameter "since" for "GET /search" must be an RFC '
                    '3339 date-time with an offset, such as '
                    '2026-01-31T09:30:00Z.',
              ),
            ),
          );
        },
      );
    }

    test(
      'When an enum value is unknown Then it is BAD_REQUEST naming the choices',
      () async {
        final (status, body) = await get('/search?status=closed&id=1');

        expect(status, HttpStatus.badRequest);
        expect(
          _issues(body),
          contains(
            containsPair(
              'message',
              'query parameter "status" for "GET /search" must be one of: '
                  'open, on_hold.',
            ),
          ),
        );
      },
    );

    test(
      'When one repeated value is invalid Then the issue names its index',
      () async {
        final (status, body) = await get('/search?status=open&id=1&id=x');

        expect(status, HttpStatus.badRequest);
        expect(
          _issues(body),
          contains(containsPair('path', ['id', 1])),
        );
      },
    );

    test(
      'When a required list is not sent Then it is a required issue',
      () async {
        final (status, body) = await get('/search?status=open');

        expect(status, HttpStatus.badRequest);
        expect(_issues(body), contains(containsPair('code', 'required')));
      },
    );
  });

  group('Given a double @PathParam', () {
    test('When a JSON number is sent Then the handler receives it', () async {
      expect(await get('/search/score/4.5'), (HttpStatus.ok, 4.5));
    });

    for (final text in ['NaN', 'Infinity', '1e999']) {
      test('When $text is sent Then it is BAD_REQUEST', () async {
        final (status, body) = await get('/search/score/$text');

        expect(status, HttpStatus.badRequest);
        expect(_issues(body), contains(containsPair('path', ['score'])));
      });
    }
  });

  group('Given a query parameter that takes one value', () {
    for (final (description, pathAndQuery, field) in [
      ('a @QueryParam', '/search?status=open&status=on_hold&id=1', 'status'),
      (
        'a DTO field',
        '/search/filter?createdBefore=2026-02-01T00:00:00Z&tags=x'
            '&limit=1&limit=2',
        'limit',
      ),
    ]) {
      test('When $description is sent twice Then it is BAD_REQUEST', () async {
        final (status, body) = await get(pathAndQuery);

        expect(status, HttpStatus.badRequest);
        expect(_issues(body), [
          allOf(
            containsPair('path', [field]),
            containsPair('code', 'invalidType'),
            containsPair('message', endsWith('must be sent only once.')),
          ),
        ]);
      });
    }
  });

  group('Given DTO fields bound to query parameters', () {
    for (final text in ['0x1F', '%2B25']) {
      test(
        'When an int field is sent as $text Then it is BAD_REQUEST',
        () async {
          final (status, body) = await get(
            '/search/filter?createdBefore=2026-02-01T00:00:00Z&tags=x'
            '&limit=$text',
          );

          expect(status, HttpStatus.badRequest);
          expect(_issues(body), contains(containsPair('path', ['limit'])));
        },
      );
    }

    test('When enum, date-time and repeated values are sent Then the DTO decodes them', () async {
      final (status, body) = await get(
        '/search/filter?createdBefore=2026-02-01T00:00:00Z'
        '&tags=x&tags=y&status=on_hold',
      );

      expect(status, HttpStatus.ok, reason: '$body');
      expect(body, {
        'ids': <int>[],
        'tags': ['x', 'y'],
        'status': 'on_hold',
        'since': '2026-02-01T00:00:00.000Z',
        'limit': 10,
      });
    });

    test(
      'When a DTO date-time has no offset Then it is BAD_REQUEST at its key',
      () async {
        final (status, body) = await get(
          '/search/filter?createdBefore=2026-02-01T00:00:00&tags=x',
        );

        expect(status, HttpStatus.badRequest);
        expect(
          _issues(body),
          contains(
            allOf(
              containsPair('path', ['createdBefore']),
              containsPair('code', 'invalidType'),
            ),
          ),
        );
      },
    );

    test('When a defaulted field is sent Then the DTO receives it', () async {
      final (status, body) = await get(
        '/search/filter?createdBefore=2026-02-01T00:00:00Z&tags=x&limit=25',
      );

      expect(status, HttpStatus.ok, reason: '$body');
      expect(body, containsPair('limit', 25));
    });

    test(
      'When a defaulted field breaks its constraints Then it is BAD_REQUEST',
      () async {
        final (status, body) = await get(
          '/search/filter?createdBefore=2026-02-01T00:00:00Z&tags=x&limit=0',
        );

        expect(status, HttpStatus.badRequest);
        expect(_issues(body), contains(containsPair('path', ['limit'])));
      },
    );

    test(
      'When a date-time field is invalid Then the issue names the field',
      () async {
        final (status, body) = await get(
          '/search/filter?createdBefore=soon&tags=x',
        );

        expect(status, HttpStatus.badRequest);
        expect(
          _issues(body),
          contains(
            allOf(
              containsPair('path', ['createdBefore']),
              containsPair('code', 'invalidType'),
            ),
          ),
        );
      },
    );
  });

  group('Given the OpenAPI document', () {
    late Map<String, Object?> parameters;

    setUpAll(() {
      final document = const SearchModule().openApiDocument();
      final operation =
          ((document['paths']! as Map)['/search']! as Map)['get']! as Map;
      parameters = {
        for (final parameter in operation['parameters']! as List)
          (parameter as Map)['name']! as String: parameter['schema'],
      };
    });

    test(
      'When it describes an enum parameter Then it lists the JSON values',
      () {
        expect(parameters['status'], {
          'type': 'string',
          'enum': ['open', 'on_hold'],
        });
      },
    );

    test(
      'When it describes a DateTime parameter Then it is a date-time string',
      () {
        expect(parameters['since'], {'type': 'string', 'format': 'date-time'});
      },
    );

    test('When it describes a repeated parameter Then it is an array', () {
      expect(parameters['id'], {
        'type': 'array',
        'items': {'type': 'integer', 'format': 'int64'},
      });
    });

    test(
      'When a DTO field has a default Then it is optional with its '
      'constraints and default',
      () {
        final document = const SearchModule().openApiDocument();
        final operation =
            ((document['paths']! as Map)['/search/filter']! as Map)['get']!
                as Map;
        final limit = (operation['parameters']! as List)
            .cast<Map<Object?, Object?>>()
            .singleWhere(
              (parameter) => parameter['name'] == 'limit',
            );

        expect(limit['required'], isFalse);
        expect(limit['schema'], {
          'type': 'integer',
          'format': 'int64',
          'minimum': 1,
          'maximum': 50,
          'default': 10,
        });
      },
    );
  });
}

List<Object?> _issues(Object? body) =>
    (((body! as Map)['error']! as Map)['details']! as Map)['issues']!
        as List<Object?>;
