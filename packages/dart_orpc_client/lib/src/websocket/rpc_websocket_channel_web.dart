import 'dart:async';

import 'package:web_socket/browser_web_socket.dart';
import 'package:web_socket/web_socket.dart';

import 'rpc_websocket_channel.dart';

Future<RpcWebSocketChannel> connect(
  Uri uri, {
  required List<String> protocols,
  Map<String, Object?> headers = const {},
  Duration? timeout,
  Duration? pingInterval,
}) async {
  if (headers.isNotEmpty) {
    throw ArgumentError.value(
      headers,
      'headers',
      'Browsers cannot send WebSocket handshake headers. Send a token with '
          'WebSocketRpcTransport.connect(bearerTokenProvider: ...).',
    );
  }
  final connecting = BrowserWebSocket.connect(uri, protocols: protocols);
  final socket = timeout == null
      ? await connecting
      : await connecting.timeout(
          timeout,
          onTimeout: () {
            // A browser cannot abort it, so close it once it opens.
            unawaited(
              connecting.then(
                (late) => late.close().catchError((Object _) {}),
                onError: (Object _) {},
              ),
            );
            throw TimeoutException('The server did not answer.', timeout);
          },
        );
  return _BrowserRpcWebSocketChannel(socket);
}

final class _BrowserRpcWebSocketChannel implements RpcWebSocketChannel {
  _BrowserRpcWebSocketChannel(this._socket);

  final WebSocket _socket;

  @override
  String? get protocol => _socket.protocol.isEmpty ? null : _socket.protocol;

  @override
  int? closeCode;

  @override
  String? closeReason;

  @override
  late final Stream<Object> messages = _socket.events.transform(
    StreamTransformer<WebSocketEvent, Object>.fromHandlers(
      handleData: (event, sink) {
        switch (event) {
          case TextDataReceived(:final text):
            sink.add(text);
          case BinaryDataReceived(:final data):
            sink.add(data);
          case CloseReceived(:final code, :final reason):
            closeCode = code;
            closeReason = reason;
            sink.close();
        }
      },
    ),
  );

  @override
  void sendText(String message) => _socket.sendText(message);

  @override
  Future<void> close(int code, String reason) async {
    // Browsers only accept 1000 and 3000-4999 from scripts.
    final allowed = code == 1000 || (code >= 3000 && code <= 4999);
    try {
      await _socket.close(allowed ? code : 1000, reason);
    } on WebSocketConnectionClosed {
      // Already closed by the peer.
    }
  }
}
