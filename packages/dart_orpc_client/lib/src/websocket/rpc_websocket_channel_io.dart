import 'dart:io';

import 'rpc_websocket_channel.dart';

Future<RpcWebSocketChannel> connect(
  Uri uri, {
  required List<String> protocols,
  Map<String, Object?> headers = const {},
  Duration? timeout,
  Duration? pingInterval,
}) async {
  // Its own client, so that a connection that takes too long can be dropped.
  final client = HttpClient()..userAgent = WebSocket.userAgent;
  try {
    final connecting = WebSocket.connect(
      uri.toString(),
      protocols: protocols,
      headers: headers,
      customClient: client,
    );
    final socket = timeout == null
        ? await connecting
        : await connecting.timeout(timeout);
    socket.pingInterval = pingInterval;
    return _IoRpcWebSocketChannel(socket);
  } finally {
    // The open WebSocket has left the client, so this leaves it alone.
    client.close(force: true);
  }
}

final class _IoRpcWebSocketChannel implements RpcWebSocketChannel {
  _IoRpcWebSocketChannel(this._socket);

  final WebSocket _socket;

  @override
  String? get protocol => _socket.protocol;

  @override
  Stream<Object> get messages => _socket.cast<Object>();

  @override
  int? get closeCode => _socket.closeCode;

  @override
  String? get closeReason => _socket.closeReason;

  @override
  void sendText(String message) => _socket.add(message);

  @override
  Future<void> close(int code, String reason) => _socket.close(code, reason);
}
