import 'package:dart_orpc_logger/dart_orpc_logger.dart';

const _log = Logger('todo');

/// Logs to the console. In an app, pass the [RpcLogger] as `observer:` to
/// `buildRpcApp`, and every call is logged and traced too.
Future<void> main() async {
  final telemetry = RpcLogger(
    resource: const RpcTelemetryResource(serviceName: 'todo-api'),
    exporters: [
      RpcConsoleExporter.pretty(),
      // Sends the same records to an OpenTelemetry collector:
      // RpcOtlpHttpExporter(endpoint: Uri.parse('http://localhost:4318')),
    ],
  );

  telemetry.run(() {
    _log.info('todo.created', attributes: {'todo.id': 1});
    _log.warn('todo.overdue', attributes: {'todo.id': 1, 'days': 3});
  });

  // Exports what is still queued.
  await telemetry.close();
}
