import 'dart:async';

import 'rpc_websocket_channel_stub.dart'
    if (dart.library.io) 'rpc_websocket_channel_io.dart'
    if (dart.library.js_interop) 'rpc_websocket_channel_web.dart'
    as platform;

/// Close code for a normal closure (RFC 6455).
const int rpcWebSocketNormalClosure = 1000;

/// Close code for a protocol error (RFC 6455).
///
/// Browsers reject this code from client scripts, so the web channel sends
/// [rpcWebSocketNormalClosure] in its place and keeps the reason.
const int rpcWebSocketProtocolError = 1002;

/// Close code for a policy violation (RFC 6455), such as a refused client.
const int rpcWebSocketPolicyViolation = 1008;

/// What a peer that closed without a code is reported as (RFC 6455).
const int rpcWebSocketNoStatus = 1005;

/// A connected WebSocket, reduced to what the RPC transport needs.
///
/// The VM implementation uses `dart:io`; the browser implementation uses the
/// browser `WebSocket`. Code that imports `dart_orpc_client` never imports
/// `dart:io` directly, so it compiles to JavaScript.
abstract interface class RpcWebSocketChannel {
  /// Subprotocol the server selected, or `null` when it selected none.
  String? get protocol;

  /// Text or binary messages from the server.
  ///
  /// The stream reports a connection failure as an error and ends when the
  /// connection closes.
  Stream<Object> get messages;

  /// The code the connection closed with, once [messages] has ended.
  int? get closeCode;

  /// Why the peer closed the connection, once [messages] has ended.
  String? get closeReason;

  /// Sends a text message.
  void sendText(String message);

  /// Closes the connection.
  Future<void> close(int code, String reason);
}

/// Opens a WebSocket to [uri] offering [protocols].
///
/// [headers] are sent with the handshake on the VM. Browsers cannot set
/// handshake headers, so on the web a non-empty [headers] map is rejected with
/// an [ArgumentError] instead of being dropped silently.
///
/// Fails with a [TimeoutException] when the connection is not open after
/// [timeout]. With a [pingInterval], the VM pings the server and closes a
/// connection that does not answer within another interval. Browsers have no
/// way to ping, so there it does nothing.
Future<RpcWebSocketChannel> connectRpcWebSocketChannel(
  Uri uri, {
  required List<String> protocols,
  Map<String, Object?> headers = const {},
  Duration? timeout,
  Duration? pingInterval,
}) => platform.connect(
  uri,
  protocols: protocols,
  headers: headers,
  timeout: timeout,
  pingInterval: pingInterval,
);
