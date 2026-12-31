import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:basic_app/test_support/shape_module.orpc.dart';
import 'package:dart_orpc/dart_orpc.dart';
import 'package:test/test.dart';

void main() {
  group('Given the shape module over HTTP', () {
    late Uri baseUri;
    late HttpClient httpClient;
    late ShapeClientRoot client;

    setUpAll(() async {
      final app = await const ShapeModule().buildRpcApp();
      final server = await app.listen(
        0,
        hostname: InternetAddress.loopbackIPv4.address,
      );
      addTearDown(() => server.close(gracePeriod: const Duration(seconds: 1)));
      baseUri = Uri.parse('http://${server.address.address}:${server.port}');
      httpClient = HttpClient();
      addTearDown(() => httpClient.close(force: true));
      final transport = HttpRpcTransport(baseUrl: baseUri.toString());
      addTearDown(transport.close);
      client = const ShapeModule().createClient(
        transports: RpcClientTransports.unary(transport),
      );
    });

    Future<(int, Object?)> post(String path, Object? body) async {
      final request = await httpClient.postUrl(baseUri.resolve(path));
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(body));
      final response = await request.close();
      return (
        response.statusCode,
        jsonDecode(await utf8.decodeStream(response)),
      );
    }

    test(
      'When the client sends a union variant Then the server dispatches on it',
      () async {
        final area = await client.shape.area(const Shape.circle(radius: 2));

        expect(area, closeTo(math.pi * 4, 1e-9));
      },
    );

    test(
      'When the server returns a union Then the client decodes the variant',
      () async {
        final scaled = await client.shape.scale(
          const Shape.rectangle(width: 2, height: 3),
        );

        expect(scaled, const Shape.rectangle(width: 4, height: 6));
      },
    );

    test('When the server returns a page of unions Then the client decodes each item', () async {
      final page = await client.shape.catalog();

      expect(page.items, shapeCatalog.take(2));
      expect(page.nextCursor, '1');
    });

    test(
      'When a nullable output has a value Then RPC and REST return it',
      () async {
        const shape = Shape.circle(radius: 2);

        expect(await client.shape.match(shape), shape);
        final (status, body) = await post('/shapes/match', shape.toJson());
        expect(status, 200);
        expect(body, {'kind': 'circle', 'radius': 2});
      },
    );

    test(
      'When a nullable output is null Then RPC and REST return null',
      () async {
        const shape = Shape.circle(radius: 9);

        expect(await client.shape.match(shape), isNull);
        expect(await post('/shapes/match', shape.toJson()), (200, null));
      },
    );

    test('When REST input names no variant Then the issue points at the discriminator', () async {
      final (status, body) = await post('/shapes/area', {'kind': 'hexagon'});

      expect(status, 400);
      expect(_issues(body), [
        {
          'path': ['kind'],
          'code': 'notOneOf',
          'message': 'kind must be one of: circle, rectangle',
        },
      ]);
    });

    test('When REST input breaks a variant constraint Then the issue points into the variant', () async {
      final (status, body) = await post('/shapes/area', {
        'kind': 'circle',
        'radius': -1,
      });

      expect(status, 400);
      expect(_issues(body), [
        {
          'path': ['radius'],
          'code': 'tooSmall',
          'message': 'radius must be greater than or equal to 0',
        },
      ]);
    });

    test(
      'When the server returns an invalid union Then it is an internal error',
      () {
        expect(
          client.shape.broken(),
          throwsA(
            isA<RpcException>()
                .having(
                  (error) => error.code,
                  'code',
                  RpcErrorCode.internalError,
                )
                .having(
                  (error) => error.message,
                  'message',
                  'Internal server error.',
                ),
          ),
        );
      },
    );
  });

  group('Given the shape module OpenAPI document', () {
    late Map<String, Object?> schemas;

    setUpAll(() {
      final document = const ShapeModule().openApiDocument();
      schemas =
          (document['components']! as Map)['schemas']! as Map<String, Object?>;
    });

    test('When the union is described Then it is a discriminated oneOf', () {
      expect(schemas['Shape'], {
        'oneOf': [
          {r'$ref': '#/components/schemas/Circle'},
          {r'$ref': '#/components/schemas/Rectangle'},
        ],
        'discriminator': {
          'propertyName': 'kind',
          'mapping': {
            'circle': '#/components/schemas/Circle',
            'rectangle': '#/components/schemas/Rectangle',
          },
        },
      });
    });

    test(
      'When a variant is described Then it requires its discriminator value',
      () {
        expect(schemas['Circle'], {
          'type': 'object',
          'properties': {
            'kind': {
              'type': 'string',
              'enum': ['circle'],
            },
            'radius': {'type': 'number', 'minimum': 0},
          },
          'required': ['kind', 'radius'],
        });
      },
    );

    test('When an output is nullable Then its schema allows null', () {
      final document = const ShapeModule().openApiDocument();
      final operation =
          ((document['paths']! as Map)['/shapes/match']! as Map)['post'] as Map;

      expect(
        jsonEncode((operation['responses'] as Map)['200']),
        contains(
          r'{"allOf":[{"$ref":"#/components/schemas/Shape"}],"nullable":true}',
        ),
      );
    });

    test('When the page is described Then its items reference the union', () {
      expect((schemas['CursorPageShape']! as Map)['properties'], {
        'items': {
          'type': 'array',
          'items': {r'$ref': '#/components/schemas/Shape'},
        },
        'nextCursor': {'type': 'string', 'nullable': true},
      });
    });
  });
}

List<Object?> _issues(Object? body) {
  final error =
      (body! as Map<String, Object?>)['error']! as Map<String, Object?>;
  final details = error['details']! as Map<String, Object?>;
  return details['issues']! as List<Object?>;
}
