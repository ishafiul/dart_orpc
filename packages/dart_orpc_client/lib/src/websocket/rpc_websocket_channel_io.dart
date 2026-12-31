import 'dart:io';

import 'rpc_websocket_channel.dart';

Future<RpcWebSocketChannel> connect(
  Uri uri, {
  required List<String> protocols,
  Map<String, Object?> headers = const {},
}) async {
  final socket = await WebSocket.connect(
    uri.toString(),
    protocols: protocols,
    headers: headers,
  );
  return _IoRpcWebSocketChannel(socket);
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
