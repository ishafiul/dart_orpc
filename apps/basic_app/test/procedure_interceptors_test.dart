import 'dart:convert';
import 'dart:io';

import 'package:basic_app/test_support/tracked_module.orpc.dart';
import 'package:dart_orpc/dart_orpc.dart';
import 'package:test/test.dart';

void main() {
  late TrackingInterceptor tracking;
  late TrackedClientRoot client;
  late Uri baseUri;
  late HttpClient httpClient;

  setUp(() async {
    tracking = TrackingInterceptor();
    final app = await const TrackedModule().buildRpcApp(
      webSocket: const RpcWebSocketServerOptions(),
      overrides: TrackedModuleOverrides(trackingInterceptor: tracking),
    );
    final server = await app.listen(
      0,
      hostname: InternetAddress.loopbackIPv4.address,
    );
    addTearDown(() => server.close(force: true));
    baseUri = Uri.parse('http://${server.address.address}:${server.port}');
    final transport = await WebSocketRpcTransport.connect(
      baseUri.replace(scheme: 'ws', path: '/rpc/ws'),
    );
    addTearDown(transport.close);
    client = const TrackedModule().createClient(
      transports: RpcClientTransports.duplex(transport),
    );
    httpClient = HttpClient();
    addTearDown(() => httpClient.close(force: true));
  });

  Future<Object?> rest(String method, String path, [Object? body]) async {
    final request = await httpClient.openUrl(method, baseUri.resolve(path));
    if (body != null) {
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(body));
    }
    final response = await request.close();
    return jsonDecode(await utf8.decodeStream(response));
  }

  group('Given a controller with an interceptor', () {
    test(
      'When a method is called over RPC and REST Then it sees both',
      () async {
        await client.tracked.count(const TrackedDto(value: 5));
        await rest('POST', '/tracked/count', {'value': 7});

        expect(tracking.events, [
          ('tracked.count', CallPhase.started, 5),
          ('tracked.count', CallPhase.returned, 6),
          ('tracked.count', CallPhase.started, 7),
          ('tracked.count', CallPhase.returned, 9),
        ]);
      },
    );

    test('When it binds a value Then the handler reads it', () async {
      expect(await client.tracked.binding(), trackedValue);
      expect(await rest('GET', '/tracked/binding'), trackedValue);
    });

    test('When a method returns nothing Then the call still passes', () async {
      await client.tracked.clear();

      expect(tracking.events, [
        ('tracked.clear', CallPhase.started, null),
        ('tracked.clear', CallPhase.returned, null),
      ]);
    });

    test(
      'When a method takes REST parameters Then the input is null',
      () async {
        expect(await rest('GET', '/tracked/items/4'), 4);
        expect(tracking.events, [
          ('tracked.item', CallPhase.started, null),
          ('tracked.item', CallPhase.returned, 4),
        ]);
      },
    );

    test(
      'When the handler throws Then the interceptor sees the error',
      () async {
        await expectLater(client.tracked.fail(), throwsA(isA<RpcException>()));

        expect(tracking.events, [
          ('tracked.fail', CallPhase.started, null),
          ('tracked.fail', CallPhase.failed, RpcErrorCode.notFound),
        ]);
      },
    );

    test('When a method streams Then the stream is wrapped', () async {
      expect(await client.tracked.ticks().toList(), [trackedValue]);
      expect(tracking.events, [
        ('tracked.ticks', CallPhase.opened, null),
        ('tracked.ticks', CallPhase.closed, null),
      ]);
    });

    test('When a method takes a stream Then it is wrapped by kind', () async {
      Stream<TrackedDto> inputs() => Stream.fromIterable(const [
        TrackedDto(value: 1),
        TrackedDto(value: 2),
      ]);

      expect(await client.tracked.sum(inputs()), 3);
      expect(await client.tracked.double(inputs()).toList(), [2, 4]);
      expect(tracking.events, [
        ('tracked.sum', CallPhase.started, null),
        ('tracked.sum', CallPhase.returned, 3),
        ('tracked.double', CallPhase.opened, null),
        ('tracked.double', CallPhase.closed, null),
      ]);
    });
  });

  group('Given a method with its own interceptor', () {
    test(
      'When it caches Then a repeat on any transport skips the handler',
      () async {
        expect(await client.tracked.count(const TrackedDto(value: 5)), 6);
        expect(await rest('POST', '/tracked/count', {'value': 5}), 6);
        expect(await client.tracked.count(const TrackedDto(value: 6)), 8);
      },
    );
  });
}
