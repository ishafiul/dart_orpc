import 'rpc_websocket_channel.dart';

Future<RpcWebSocketChannel> connect(
  Uri uri, {
  required List<String> protocols,
  Map<String, Object?> headers = const {},
  Duration? timeout,
  Duration? pingInterval,
}) {
  throw UnsupportedError(
    'WebSocketRpcTransport needs dart:io or a browser WebSocket.',
  );
}
