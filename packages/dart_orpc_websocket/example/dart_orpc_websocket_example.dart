import 'package:dart_orpc_client/dart_orpc_client.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:dart_orpc_websocket/dart_orpc_websocket.dart';

/// Streams a countdown to a client over one WebSocket.
///
/// In an app, `dart_orpc_generator` writes the registry and the typed client.
Future<void> main() async {
  final procedures = RpcProcedureRegistry([
    RpcStreamProcedure<int, int>(
      method: 'timer.countdown',
      metadata: const ProcedureMetadata(
        rpcMethod: 'timer.countdown',
        controllerNamespace: 'timer',
        methodName: 'countdown',
        outputTypeCode: 'int',
      ),
      decodeInput: (raw) => switch (raw) {
        final int from => from,
        _ => throw RpcException.badRequest('A number is required.'),
      },
      encodeOutput: (left) => left,
      handler: (context, from) =>
          Stream.fromIterable([for (var left = from; left >= 0; left--) left]),
    ),
  ]);
  final app = RpcHttpApp(
    procedures: procedures,
    upgradeHandlers: [RpcWebSocketUpgradeHandler(procedures: procedures)],
  );
  final server = await app.listen(0, hostname: '127.0.0.1');

  final transport = await WebSocketRpcTransport.connect(
    Uri.parse('ws://127.0.0.1:${server.port}/rpc/ws'),
  );
  final countdown = RpcStreamCaller(transport).call<int>(
    method: 'timer.countdown',
    input: 3,
    decode: (json) => json! as int,
  );
  await for (final left in countdown) {
    print(left);
  }

  await transport.close();
  await server.close();
}
