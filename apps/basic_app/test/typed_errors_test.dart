import 'dart:convert';
import 'dart:io';

import 'package:basic_app/test_support/order_module.orpc.dart';
import 'package:dart_orpc/dart_orpc.dart';
import 'package:dart_orpc/testing.dart';
import 'package:test/test.dart';

void main() {
  group('Given the order module over HTTP', () {
    late Uri baseUri;
    late HttpClient httpClient;
    late OrderClientRoot client;

    setUpAll(() async {
      final app = await const OrderModule().buildRpcApp();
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
      client = const OrderModule().createClient(
        transports: RpcClientTransports.unary(transport),
      );
    });

    test(
      'When an item is sold out Then the client decodes OutOfStock',
      () async {
        final error = await _rpcError(
          client.order.place(const PlaceOrderDto(sku: soldOutSku, card: 'ok')),
        );

        expect(error.code.wireName, 'OUT_OF_STOCK');
        expect(error.statusCode, 409);
        expect(error.message, 'The item is out of stock.');
        expect(
          error.outOfStock,
          const OutOfStock(sku: soldOutSku, available: 0),
        );
        expect(error.paymentDeclined, isNull);
      },
    );

    test(
      'When the payment is declined Then the client decodes PaymentDeclined',
      () async {
        final error = await _rpcError(
          client.order.place(
            const PlaceOrderDto(sku: 'a1', card: declinedCard),
          ),
        );

        expect(error.code.wireName, 'PAYMENT_DECLINED');
        expect(error.statusCode, 402);
        expect(error.paymentDeclined?.reason, 'insufficient_funds');
        expect(error.paymentDeclined?.retryable, isFalse);
        expect(error.outOfStock, isNull);
      },
    );

    test(
      'When the cart is locked Then the client gets the application code',
      () async {
        final error = await _rpcError(
          client.order.place(const PlaceOrderDto(sku: lockedSku, card: 'ok')),
        );

        expect(error.code, cartLocked);
        expect(error.statusCode, 423);
        expect(error.details, isNull);
      },
    );

    test('When the order is placed over REST Then the status and envelope match RPC', () async {
      final request = await httpClient.postUrl(baseUri.resolve('/orders'));
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode({'sku': soldOutSku, 'card': 'ok'}));
      final response = await request.close();
      final body = jsonDecode(await utf8.decodeStream(response));

      expect(response.statusCode, 409);
      expect(body, {
        'error': {
          'code': 'OUT_OF_STOCK',
          'message': 'The item is out of stock.',
          'details': {'sku': soldOutSku, 'available': 0},
        },
      });
    });
  });

  group('Given a request the order module does not serve', () {
    late Uri baseUri;

    setUpAll(() async {
      final app = await const OrderModule().buildRpcApp();
      final server = await app.listen(
        0,
        hostname: InternetAddress.loopbackIPv4.address,
      );
      addTearDown(() => server.close(gracePeriod: const Duration(seconds: 1)));
      baseUri = Uri.parse('http://${server.address.address}:${server.port}');
    });

    test(
      'When the client posts to an unknown path Then it gets NOT_FOUND',
      () async {
        final transport = HttpRpcTransport(
          baseUrl: baseUri.toString(),
          endpointPath: '/api/rpc',
        );
        addTearDown(transport.close);
        final client = const OrderModule().createClient(
          transports: RpcClientTransports.unary(transport),
        );

        final error = await _rpcError(
          client.order.place(const PlaceOrderDto(sku: 'a1', card: 'ok')),
        );

        expect(error.code, RpcErrorCode.notFound);
        expect(error.statusCode, 404);
      },
    );

    test(
      'When a REST path gets the wrong method Then it is METHOD_NOT_ALLOWED',
      () async {
        final httpClient = HttpClient();
        addTearDown(() => httpClient.close(force: true));
        final request = await httpClient.getUrl(baseUri.resolve('/orders'));
        final response = await request.close();
        final body = jsonDecode(await utf8.decodeStream(response));

        expect(response.statusCode, 405);
        expect(response.headers.value('allow'), 'OPTIONS, POST');
        expect(body, {
          'error': {
            'code': 'METHOD_NOT_ALLOWED',
            'message': 'REST endpoint only accepts OPTIONS, POST requests.',
          },
        });
      },
    );
  });

  group('Given the order module on an in-memory transport', () {
    test(
      'When an item is sold out Then the typed details survive the round trip',
      () async {
        final app = await const OrderModule().buildRpcApp();
        addTearDown(app.close);
        final client = const OrderModule().createClient(
          transports: RpcClientTransports.duplex(InMemoryRpcTransport(app)),
        );

        final error = await _rpcError(
          client.order.place(const PlaceOrderDto(sku: soldOutSku, card: 'ok')),
        );

        expect(error.statusCode, 409);
        expect(error.outOfStock?.available, 0);
      },
    );
  });

  group('Given the order module OpenAPI document', () {
    late JsonObject document;

    setUpAll(() {
      document = const OrderModule().openApiDocument();
    });

    Object? responses([List<Object> path = const []]) =>
        _at(document, ['paths', '/orders', 'post', 'responses', ...path]);

    test('When read Then it lists the declared and framework errors', () {
      expect((responses()! as JsonObject).keys, [
        '200',
        '400',
        '402',
        '409',
        '413',
        '415',
        '423',
        '500',
        'default',
      ]);
      expect(responses(['423', 'description']), 'CART_LOCKED');
    });

    test('When read Then typed errors reference their details schema', () {
      expect(
        responses([
          '409',
          'content',
          'application/json',
          'schema',
          'allOf',
          1,
          'properties',
          'error',
          'properties',
          'details',
        ]),
        {r'$ref': '#/components/schemas/OutOfStock'},
      );
      expect(
        _at(document, ['components', 'schemas', 'OutOfStock', 'required']),
        unorderedEquals(['sku', 'available']),
      );
      expect(
        _at(document, ['components', 'schemas', 'PaymentDeclined', 'required']),
        ['reason'],
      );
    });
  });
}

Object? _at(Object? json, List<Object> path) {
  var current = json;
  for (final segment in path) {
    current = switch ((current, segment)) {
      (final JsonObject object, final String key) => object[key],
      (final List<Object?> list, final int index) => list[index],
      _ => fail('No $segment in $current.'),
    };
  }
  return current;
}

Future<RpcException> _rpcError(Future<Object?> call) async {
  try {
    await call;
  } on RpcException catch (error) {
    return error;
  }
  fail('Expected an RpcException.');
}
