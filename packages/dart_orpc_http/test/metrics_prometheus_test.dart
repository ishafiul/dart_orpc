import 'dart:convert';
import 'dart:io';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:test/test.dart';

const _prometheusAccept =
    'application/openmetrics-text;version=1.0.0;q=0.6,'
    'text/plain;version=0.0.4;q=0.5,*/*;q=0.1';

void main() {
  group('Given an app that serves metrics', () {
    late RpcHttpServer server;
    late HttpClient client;

    Future<void> start([RpcHttpBasicAuth? basicAuth]) async {
      server = await RpcHttpApp(
        procedures: RpcProcedureRegistry(const []),
        metrics: RpcHttpMetricsOptions(basicAuth: basicAuth),
        routes: [
          RpcHttpRoute.get(
            '/items/:id',
            (_, _, _) => const RpcHttpResponse(statusCode: 200, body: 'ok'),
          ),
        ],
      ).listen(0, hostname: InternetAddress.loopbackIPv4.address);
      client = HttpClient();
      addTearDown(() async {
        client.close(force: true);
        await server.close(force: true);
      });
    }

    Future<(HttpClientResponse, String)> get(
      String path, [
      Map<String, String> headers = const {},
    ]) async {
      final request = await client.getUrl(
        Uri.parse('http://${server.address.address}:${server.port}$path'),
      );
      headers.forEach(request.headers.set);
      final response = await request.close();
      return (response, await utf8.decodeStream(response));
    }

    test('When Prometheus scrapes it Then it gets the text format with '
        'counters and a histogram per route', () async {
      await start();
      await get('/items/1');
      await get('/items/2');
      await get('/nothing');

      final (response, body) = await get('/metrics', {
        'accept': _prometheusAccept,
      });

      expect(
        response.headers.value('content-type'),
        'text/plain; version=0.0.4; charset=utf-8',
      );
      expect(response.headers.value('vary'), 'Accept');
      final lines = const LineSplitter().convert(body);
      const item = 'method="GET",route="/items/:id"';
      const duration = 'dart_orpc_http_request_duration_seconds';
      expect(
        lines,
        containsAll([
          '# TYPE process_resident_memory_bytes gauge',
          'dart_orpc_http_active_requests 1',
          '# TYPE dart_orpc_http_requests_total counter',
          'dart_orpc_http_requests_total{$item} 2',
          'dart_orpc_http_request_errors_total{$item} 0',
          'dart_orpc_http_sent_bytes_total{$item} 4',
          '# TYPE $duration histogram',
          '${duration}_bucket{$item,le="+Inf"} 2',
          '${duration}_count{$item} 2',
        ]),
      );
      expect(
        body,
        contains(
          'dart_orpc_http_request_errors_total'
          '{method="GET",route="/unmatched"} 1',
        ),
      );
      final sample = RegExp(
        r'^[a-z_]+(\{[a-z]+="[^"]*"(,[a-z]+="[^"]*")*\})? [0-9.e+-]+$',
      );
      for (final line in lines) {
        expect(line, anyOf(startsWith('# '), matches(sample)));
      }
    });

    for (final accept in [
      null,
      '*/*',
      'application/json, text/plain, */*',
      'text/html,application/xhtml+xml,*/*;q=0.8',
    ]) {
      test('When a client accepts $accept Then it gets JSON', () async {
        await start();

        final (response, body) = await get('/metrics', {'accept': ?accept});

        expect(response.headers.contentType?.mimeType, 'application/json');
        expect(jsonDecode(body), containsPair('active_requests', 1));
      });
    }

    test('When it has basicAuth Then only the credentials open it', () async {
      await start(
        const RpcHttpBasicAuth(username: 'prometheus', password: 'secret'),
      );
      String basic(String credentials) =>
          'Basic ${base64Encode(utf8.encode(credentials))}';

      final (anonymous, refusal) = await get('/metrics');
      final (wrong, _) = await get('/metrics', {
        'authorization': basic('prometheus:guess'),
      });
      final (right, _) = await get('/metrics', {
        'authorization': basic('prometheus:secret'),
      });

      expect(anonymous.statusCode, HttpStatus.unauthorized);
      expect(anonymous.headers.value('www-authenticate'), contains('Basic'));
      expect(refusal, isNot(contains('memory')));
      expect(wrong.statusCode, HttpStatus.unauthorized);
      expect(right.statusCode, HttpStatus.ok);
      expect((await get('/items/1')).$1.statusCode, HttpStatus.ok);
    });
  });
}
