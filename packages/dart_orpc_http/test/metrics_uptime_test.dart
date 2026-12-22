import 'dart:convert';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:test/test.dart';

void main() {
  test('Given a handler that has run for a second When its metrics are first '
      'read Then the uptime counts that second', () async {
    final handler = createRpcHttpHandler(
      procedures: RpcProcedureRegistry(const []),
      metrics: const RpcHttpMetricsOptions(),
    );
    await Future<void>.delayed(const Duration(milliseconds: 1100));

    final response = await handler(
      RpcHttpRequest(method: 'GET', path: '/metrics'),
    );

    final body = switch (response.body) {
      final List<int> bytes => utf8.decode(bytes),
      final other => '$other',
    };
    expect(jsonDecode(body), containsPair('uptime_seconds', 1));
  });
}
