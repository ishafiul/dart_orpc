import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';

/// Serves one procedure at `POST /rpc`, and a health check at `/health`.
///
/// In an app, `dart_orpc_generator` writes the registry and a `buildRpcApp()`
/// that creates the [RpcHttpApp]. Try it with:
///
/// ```sh
/// curl localhost:3000/rpc -H 'content-type: application/json' \
///   -d '{"method":"hello.say","input":"Dart"}'
/// ```
Future<void> main() async {
  final app = RpcHttpApp(
    procedures: RpcProcedureRegistry([
      RpcUnaryProcedure<String, String>(
        method: 'hello.say',
        metadata: const ProcedureMetadata(
          rpcMethod: 'hello.say',
          controllerNamespace: 'hello',
          methodName: 'say',
          outputTypeCode: 'String',
        ),
        decodeInput: (raw) => switch (raw) {
          final String name => name,
          _ => throw RpcException.badRequest('A name is required.'),
        },
        encodeOutput: (greeting) => greeting,
        handler: (context, name) => 'Hello, $name!',
      ),
    ]),
    health: const RpcHttpHealthOptions(),
  );

  final server = await app.listen(3000, hostname: '127.0.0.1');
  print('Listening on port ${server.port}');
}
