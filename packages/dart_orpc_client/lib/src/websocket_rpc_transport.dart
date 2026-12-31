import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:dart_orpc_core/dart_orpc_core.dart';

import 'rpc_call_options.dart';
import 'rpc_client_exception.dart';
import 'rpc_transport.dart';
import 'rpc_websocket_protocol.dart';
import 'websocket/rpc_websocket_channel.dart';

/// How a [WebSocketRpcTransport] reconnects after it loses its connection.
///
/// Before reconnect attempt `n` the transport waits `retry.backoff(n)`, and
/// it gives up after `retry.maxAttempts` failed attempts. A connection that
/// drops before the server answered anything and before [stableAfter] is a
/// failed attempt too; when the server closed it with 1008 (policy
/// violation), the transport gives up at once. While it reconnects, new
/// calls wait for the new connection. On loss:
///
/// * Unary calls already sent fail with a connection error, since the server
///   may have run them; replaying them is the caller's decision.
/// * A stream whose events carry cursors (`@ResumableStream`) resumes after
///   the last event it delivered. A stream that has delivered nothing yet
///   subscribes again. Any other stream fails with a connection error,
///   because resubscribing would deliver its events twice.
final class WebSocketReconnectPolicy {
  const WebSocketReconnectPolicy({
    this.retry = const RetryPolicy(
      maxAttempts: 8,
      initialDelay: Duration(milliseconds: 250),
      maxDelay: Duration(seconds: 30),
    ),
    this.stableAfter = const Duration(seconds: 10),
    this.delay = const SystemDelay(),
    this.random,
  });

  final RetryPolicy retry;

  /// How long a connection on which the server answers nothing must stay up
  /// to count as working, which starts the attempts over.
  final Duration stableAfter;

  /// Waits out each backoff; tests pass a `RecordingDelay`.
  final Delay delay;

  /// The jitter source; `null` uses a shared [Random].
  final Random? random;
}

/// The connection state of a [WebSocketRpcTransport].
enum WebSocketConnectionState {
  connected,

  /// The connection was lost and the transport is opening a new one.
  reconnecting,

  /// The transport was closed, or gave up reconnecting.
  closed,
}

final class WebSocketRpcTransport
    implements RpcDuplexTransport, RpcInputStreamTransport {
  WebSocketRpcTransport._({
    required Uri uri,
    required Map<String, Object?> headers,
    required RpcBearerTokenProvider? bearerTokenProvider,
    required RpcWebSocketChannel socket,
    required RpcWebSocketFrameCodec codec,
    required WebSocketReconnectPolicy? reconnect,
    required Duration? connectTimeout,
    required Duration? pingInterval,
  }) : _uri = uri,
       _connectTimeout = connectTimeout,
       _pingInterval = pingInterval,
       _headers = headers,
       _bearerTokenProvider = bearerTokenProvider,
       _codec = codec,
       _reconnect = reconnect {
    _attach(socket);
  }

  /// Connects to [uri]. With a [reconnect] policy the transport survives
  /// connection loss as [WebSocketReconnectPolicy] describes; without one,
  /// a lost connection fails every call and closes the transport.
  ///
  /// [headers] go with the upgrade, which browsers do not allow. The token of
  /// [bearerTokenProvider] is sent in the first message instead, so it works
  /// on every platform and stays out of URLs and access logs. It is asked for
  /// on each connection, and again by [refreshBearerToken]; `null` sends no
  /// token. The server must set
  /// `RpcWebSocketServerOptions(acceptBearerTokens: true)`.
  ///
  /// A connection that is not open after [connectTimeout] fails with a
  /// connection error, on each reconnect attempt too; `null` waits as long as
  /// the platform does.
  ///
  /// On the Dart VM the client pings the server every [pingInterval], and
  /// treats a connection on which no answer comes within another interval as
  /// lost. That finds one that died silently, for example because the network
  /// changed; `null` turns it off. Browsers do not let a page send pings, so
  /// it does nothing there.
  static Future<WebSocketRpcTransport> connect(
    Uri uri, {
    int maxFrameBytes = 1024 * 1024,
    Map<String, Object?> headers = const {},
    RpcBearerTokenProvider? bearerTokenProvider,
    WebSocketReconnectPolicy? reconnect,
    Duration? connectTimeout = const Duration(seconds: 10),
    Duration? pingInterval = const Duration(seconds: 30),
  }) async {
    final codec = RpcWebSocketFrameCodec(maxFrameBytes: maxFrameBytes);
    final token = await bearerTokenProvider?.call();
    final socket = await _open(uri, headers, connectTimeout, pingInterval);
    if (token != null) await _authenticate(socket, codec, token);
    return WebSocketRpcTransport._(
      uri: uri,
      headers: headers,
      bearerTokenProvider: bearerTokenProvider,
      socket: socket,
      codec: codec,
      reconnect: reconnect,
      connectTimeout: connectTimeout,
      pingInterval: pingInterval,
    );
  }

  final Uri _uri;
  final Map<String, Object?> _headers;
  final RpcBearerTokenProvider? _bearerTokenProvider;
  final RpcWebSocketFrameCodec _codec;
  final WebSocketReconnectPolicy? _reconnect;
  final Duration? _connectTimeout;
  final Duration? _pingInterval;
  final Map<String, _PendingClientCall> _pending = {};
  final _states = StreamController<WebSocketConnectionState>.broadcast();
  final _closeSource = RpcCancellationSource();
  RpcWebSocketChannel? _socket;
  StreamSubscription<Object?>? _incoming;
  var _state = WebSocketConnectionState.connected;
  var _nextId = 0;
  var _tokenRefreshes = 0;

  /// Reconnect attempts since the last connection that worked.
  var _attempts = 0;

  /// Whether the server sent anything on the current connection.
  var _answered = false;
  final _uptime = Stopwatch();
  Future<void>? _closing;

  int get pendingCalls => _pending.length;

  WebSocketConnectionState get state => _state;

  /// Asks the `bearerTokenProvider` for a token and gives it to the server.
  ///
  /// Call it when the token changes: after a sign-in, before it expires, or
  /// when a call fails with `UNAUTHORIZED`. Calls started after it completes
  /// use the new token; calls already running keep theirs. A `null` token
  /// signs later calls out.
  ///
  /// Throws a [StateError] when the transport has no provider.
  Future<void> refreshBearerToken() async {
    final provider = _bearerTokenProvider;
    if (provider == null) {
      throw StateError(
        'refreshBearerToken needs WebSocketRpcTransport.connect('
        'bearerTokenProvider: ...).',
      );
    }
    final refresh = ++_tokenRefreshes;
    final token = await provider();
    if (_closed) throw _closedTransport;
    // A refresh that started later has a token at least as new.
    if (refresh != _tokenRefreshes) return;
    // While reconnecting, the new connection asks for the token itself.
    _socket?.sendText(_codec.encode(RpcWebSocketAuthFrame(token)));
  }

  /// Every change of [state], as it happens.
  Stream<WebSocketConnectionState> get stateChanges => _states.stream;

  bool get _closed => _state == WebSocketConnectionState.closed;

  @override
  Future<Object?> send(RpcRequest request) {
    if (_closed) {
      return Future<Object?>.error(_closedTransport);
    }
    final call = _PendingUnaryCall(request);
    _start(_allocateId(), call);
    return call.completer.future;
  }

  @override
  Stream<Object?> subscribe(RpcRequest request) {
    late StreamController<Object?> controller;
    String? callId;
    controller = StreamController<Object?>(
      onListen: () {
        if (_closed) {
          controller.addError(_closedTransport);
          unawaited(controller.close());
          return;
        }
        final id = callId = _allocateId();
        _start(id, _PendingStreamCall(request, controller));
      },
      onCancel: () {
        final id = callId;
        final call = id == null ? null : _pending.remove(id);
        if (call != null && call.sent && _socket != null) {
          _trySend(RpcWebSocketCancelFrame(id!));
        }
      },
    );
    return controller.stream;
  }

  @override
  Stream<Object?> clientStream(String method, Stream<Object?> inputs) =>
      _openInputStream(method, inputs, RpcWebSocketCallKind.clientStream);

  @override
  Stream<Object?> bidiStream(String method, Stream<Object?> inputs) =>
      _openInputStream(method, inputs, RpcWebSocketCallKind.bidiStream);

  /// Starts a call that streams [inputs]. They are read only once the server
  /// grants them with `pull` frames, and never past the granted count.
  Stream<Object?> _openInputStream(
    String method,
    Stream<Object?> inputs,
    RpcWebSocketCallKind kind,
  ) {
    late StreamController<Object?> controller;
    String? callId;
    controller = StreamController<Object?>(
      onListen: () {
        if (_closed) {
          controller.addError(_closedTransport);
          unawaited(controller.close());
          return;
        }
        final id = callId = _allocateId();
        _start(
          id,
          _PendingInputStreamCall(
            RpcRequest(method: method),
            controller,
            inputs: inputs,
            kind: kind,
          ),
        );
      },
      onCancel: () {
        final id = callId;
        final call = id == null ? null : _pending.remove(id);
        if (call is! _PendingInputStreamCall) return null;
        if (call.sent && _socket != null) {
          _trySend(RpcWebSocketCancelFrame(id!));
        }
        return call.stopInputs();
      },
    );
    return controller.stream;
  }

  /// Adds [count] credits to call [id] and sends inputs while it has some.
  void _grant(String id, int count) {
    final call = _pending[id];
    if (call == null) return;
    if (call is! _PendingInputStreamCall) {
      _protocolFailure('Unexpected pull frame for call "$id".');
      return;
    }
    call.credits += count;
    final subscription = call.inputSubscription;
    if (subscription != null) {
      if (subscription.isPaused) subscription.resume();
      return;
    }
    if (call.inputsDone) return;
    call.inputSubscription = call.inputs.listen(
      (input) {
        if (_pending[id] != call) return;
        if (!_sendInput(id, call, RpcWebSocketSendFrame(id: id, data: input))) {
          return;
        }
        if (--call.credits == 0) call.inputSubscription?.pause();
      },
      onError: (Object error, StackTrace stackTrace) =>
          _abortInputStream(id, call, error),
      onDone: () {
        call
          ..inputsDone = true
          ..inputSubscription = null;
        if (_pending[id] == call) {
          _sendInput(id, call, RpcWebSocketEndFrame(id));
        }
      },
      cancelOnError: true,
    );
  }

  /// Sends one input-stream frame. When it cannot be encoded or sent, the
  /// call fails and the server is told to cancel it.
  bool _sendInput(
    String id,
    _PendingInputStreamCall call,
    RpcWebSocketFrame frame,
  ) {
    final socket = _socket;
    if (socket == null) return false;
    try {
      socket.sendText(_codec.encode(frame));
      return true;
    } on Object catch (error) {
      _abortInputStream(id, call, _encodingFailure(call.request.method, error));
      return false;
    }
  }

  /// Fails [call] with [error] on the client and cancels it on the server.
  void _abortInputStream(
    String id,
    _PendingInputStreamCall call,
    Object error,
  ) {
    if (_pending[id] != call) return;
    _pending.remove(id);
    _trySend(RpcWebSocketCancelFrame(id));
    call.fail(error);
  }

  /// Registers [call] and sends it now, or once the transport reconnects.
  void _start(String id, _PendingClientCall call) {
    _pending[id] = call;
    if (_socket != null) _sendCall(id, call);
  }

  void _sendCall(String id, _PendingClientCall call) {
    final request = call.request;
    try {
      _socket!.sendText(
        _codec.encode(
          RpcWebSocketCallFrame(
            id: id,
            kind: switch (call) {
              _PendingUnaryCall() => RpcWebSocketCallKind.unary,
              _PendingStreamCall() => RpcWebSocketCallKind.stream,
              _PendingInputStreamCall(:final kind) => kind,
            },
            method: request.method,
            input: request.input,
            resumeAfter: switch (call) {
              _PendingStreamCall(:final lastCursor) => lastCursor,
              _PendingUnaryCall() || _PendingInputStreamCall() => null,
            },
          ),
        ),
      );
      call.sent = true;
    } on Object catch (error) {
      _pending.remove(id);
      call.fail(_encodingFailure(request.method, error));
    }
  }

  static RpcClientException _encodingFailure(String method, Object error) =>
      error is JsonUnsupportedObjectError && error.unsupportedObject is RpcFile
      ? RpcClientException(
          'RPC method "$method" sends files, which need '
          'HttpRpcTransport: WebSocket frames carry only JSON.',
          kind: RpcClientErrorKind.encoding,
          cause: error,
        )
      : _asClientException(error, RpcClientErrorKind.encoding);

  void _attach(RpcWebSocketChannel socket) {
    _socket = socket;
    _answered = false;
    _uptime
      ..reset()
      ..start();
    _incoming = socket.messages.listen(
      _onMessage,
      onError: (Object error, StackTrace stackTrace) => _onConnectionLost(
        RpcClientException(
          'WebSocket connection failed: $error',
          kind: RpcClientErrorKind.connection,
          cause: error,
        ),
      ),
      onDone: () => _onConnectionLost(
        RpcClientException(
          _closeMessage(socket),
          kind: RpcClientErrorKind.connection,
        ),
        closeCode: socket.closeCode,
      ),
      cancelOnError: true,
    );
  }

  static String _closeMessage(RpcWebSocketChannel socket) {
    final code = socket.closeCode;
    if (code == null || code == rpcWebSocketNoStatus) {
      return 'WebSocket connection closed.';
    }
    final reason = socket.closeReason ?? '';
    return reason.isEmpty
        ? 'WebSocket connection closed with code $code.'
        : 'WebSocket connection closed with code $code: $reason';
  }

  void _onConnectionLost(RpcClientException error, {int? closeCode}) {
    if (_closed || _socket == null) return;
    _socket = null;
    _incoming = null;
    final reconnect = _reconnect;
    final worked =
        _answered ||
        (reconnect != null && _uptime.elapsed >= reconnect.stableAfter);
    if (worked) _attempts = 0;
    // A server that refuses the client does so again. One that closes a
    // working connection with 1008, because the client read too slowly, will
    // take it back.
    if (reconnect == null ||
        (!worked && closeCode == rpcWebSocketPolicyViolation)) {
      _setState(WebSocketConnectionState.closed);
      _failAll(error);
      return;
    }

    for (final MapEntry(key: id, value: call) in _pending.entries.toList()) {
      final survives = switch (call) {
        _PendingUnaryCall(:final sent) => !sent,
        _PendingStreamCall(:final lastCursor, :final delivered) =>
          lastCursor != null || !delivered,
        // The server's half of a streamed-input call dies with the
        // connection, and the inputs already sent cannot be replayed.
        _PendingInputStreamCall(:final sent) => !sent,
      };
      if (!survives) {
        _pending.remove(id);
        call.fail(error);
      }
      call.sent = false;
    }
    _setState(WebSocketConnectionState.reconnecting);
    unawaited(_reconnectLoop(reconnect, error));
  }

  Future<void> _reconnectLoop(
    WebSocketReconnectPolicy policy,
    RpcClientException lost,
  ) async {
    Object failure = lost;
    final cancellation = _closeSource.signal;
    while (_attempts < policy.retry.maxAttempts) {
      _attempts++;
      try {
        await policy.delay.wait(
          policy.retry.backoff(_attempts, random: policy.random),
          cancellation: cancellation,
        );
        var refresh = _tokenRefreshes;
        var token = await _tokenForReconnect();
        if (_closed) return;
        final socket = await _open(
          _uri,
          _headers,
          _connectTimeout,
          _pingInterval,
        );
        // A refresh meanwhile found no connection to give its token to.
        while (!_closed && refresh != _tokenRefreshes) {
          refresh = _tokenRefreshes;
          token = await _tokenForReconnect();
        }
        if (_closed) {
          await socket.close(rpcWebSocketNormalClosure, 'Client closed.');
          return;
        }
        if (token != null) await _authenticate(socket, _codec, token);
        _attach(socket);
        _setState(WebSocketConnectionState.connected);
        for (final MapEntry(key: id, value: call)
            in _pending.entries.toList()) {
          if (_socket != socket) return;
          _sendCall(id, call);
        }
        return;
      } on Object catch (error) {
        if (_closed) return;
        failure = error;
        final retryable =
            error is RpcClientException &&
            error.kind == RpcClientErrorKind.connection;
        if (!retryable) break;
      }
    }
    _setState(WebSocketConnectionState.closed);
    _failAll(
      RpcClientException(
        'WebSocket RPC transport could not reconnect to $_uri: $failure',
        kind: RpcClientErrorKind.connection,
        cause: failure,
      ),
    );
  }

  /// The token for a new connection. A provider that fails, as one that
  /// fetches the token does while offline, counts as a failed attempt.
  Future<String?> _tokenForReconnect() async {
    try {
      return await _bearerTokenProvider?.call();
    } on Object catch (error) {
      throw RpcClientException(
        'The bearer token provider failed: $error',
        kind: RpcClientErrorKind.connection,
        cause: error,
      );
    }
  }

  void _onMessage(Object? message) {
    final RpcWebSocketFrame frame;
    try {
      frame = _codec.decode(message);
    } on Object catch (error) {
      _failAll(_asClientException(error, RpcClientErrorKind.invalidResponse));
      unawaited(
        close(code: rpcWebSocketProtocolError, reason: 'Invalid server frame.'),
      );
      return;
    }
    _answered = true;

    switch (frame) {
      case RpcWebSocketResultFrame(:final id) ||
              RpcWebSocketNextFrame(:final id) ||
              RpcWebSocketCompleteFrame(:final id) ||
              RpcWebSocketErrorFrame(:final id)
          when _hasEnded(id):
        // Sent before the server saw our cancel.
        return;
      case RpcWebSocketResultFrame(:final id, :final data):
        final call = _pending[id];
        if (call is _PendingUnaryCall && !call.completer.isCompleted) {
          _pending.remove(id);
          call.completer.complete(data);
        } else if (call is _PendingInputStreamCall &&
            call.kind == RpcWebSocketCallKind.clientStream) {
          _pending.remove(id);
          call.finish(data);
        } else {
          _protocolFailure('Unexpected result frame for call "$id".');
        }
      case RpcWebSocketNextFrame(:final id, :final data, :final cursor):
        final call = _pending[id];
        if (call is _PendingStreamCall && !call.controller.isClosed) {
          call
            ..delivered = true
            ..lastCursor = cursor;
          call.controller.add(data);
        } else if (call is _PendingInputStreamCall &&
            call.kind == RpcWebSocketCallKind.bidiStream) {
          call.controller.add(data);
        } else {
          _protocolFailure('Unexpected next frame for call "$id".');
        }
      case RpcWebSocketCompleteFrame(:final id):
        final call = _pending[id];
        if (call is _PendingStreamCall) {
          _pending.remove(id);
          unawaited(call.controller.close());
        } else if (call is _PendingInputStreamCall &&
            call.kind == RpcWebSocketCallKind.bidiStream) {
          _pending.remove(id);
          call.finish();
        } else {
          _protocolFailure('Unexpected complete frame for call "$id".');
        }
      case RpcWebSocketErrorFrame(:final id, :final error):
        final call = _pending.remove(id);
        if (call == null) {
          _protocolFailure('Unexpected error frame for call "$id".');
          return;
        }
        final rpcCode = RpcErrorCode.tryFromWire(error.code);
        call.fail(
          rpcCode == null
              ? RpcClientException(
                  'WebSocket RPC returned malformed error code "${error.code}".',
                  kind: RpcClientErrorKind.invalidResponse,
                )
              : RpcException(
                  code: rpcCode,
                  message: error.message,
                  details: error.details,
                ),
        );
      case RpcWebSocketPullFrame(:final id, :final count):
        _grant(id, count);
      default:
        _protocolFailure('Server sent a client-only frame.');
    }
  }

  /// Whether [id] is of a call this transport made and has dropped since.
  bool _hasEnded(String id) {
    final number = int.tryParse(id);
    return number != null &&
        number > 0 &&
        number <= _nextId &&
        !_pending.containsKey(id);
  }

  void _protocolFailure(String message) {
    final error = RpcClientException(
      message,
      kind: RpcClientErrorKind.invalidResponse,
    );
    _failAll(error);
    unawaited(
      close(code: rpcWebSocketProtocolError, reason: 'Invalid server frame.'),
    );
  }

  /// Sends a frame that may be lost without harm, such as a cancel.
  void _trySend(RpcWebSocketFrame frame) {
    try {
      _socket?.sendText(_codec.encode(frame));
    } on Object {
      // The connection is going away; the server drops the call with it.
    }
  }

  String _allocateId() {
    _nextId++;
    return _nextId.toString();
  }

  Future<void> close({
    int code = rpcWebSocketNormalClosure,
    String reason = 'Client closed.',
  }) {
    return _closing ??= _close(code, reason);
  }

  Future<void> _close(int code, String reason) async {
    final socket = _socket;
    final incoming = _incoming;
    _socket = null;
    _incoming = null;
    _setState(WebSocketConnectionState.closed);
    _closeSource.cancel();
    _failAll(_closedTransport);
    await incoming?.cancel();
    await socket?.close(code, reason);
  }

  void _setState(WebSocketConnectionState state) {
    if (_state == state) return;
    _state = state;
    _states.add(state);
    if (state == WebSocketConnectionState.closed) unawaited(_states.close());
  }

  void _failAll(Object error) {
    final calls = _pending.values.toList(growable: false);
    _pending.clear();
    for (final call in calls) {
      call.fail(error);
    }
  }

  static Future<RpcWebSocketChannel> _open(
    Uri uri,
    Map<String, Object?> headers,
    Duration? timeout,
    Duration? pingInterval,
  ) async {
    final RpcWebSocketChannel socket;
    try {
      socket = await connectRpcWebSocketChannel(
        uri,
        protocols: const [rpcWebSocketSubprotocol],
        headers: headers,
        timeout: timeout,
        pingInterval: pingInterval,
      );
    } on ArgumentError {
      rethrow;
    } on TimeoutException catch (error) {
      throw RpcClientException(
        'Failed to connect WebSocket RPC transport to $uri: no answer within '
        '${timeout?.inMilliseconds} ms.',
        kind: RpcClientErrorKind.connection,
        cause: error,
      );
    } on Object catch (error) {
      throw RpcClientException(
        'Failed to connect WebSocket RPC transport to $uri: $error',
        kind: RpcClientErrorKind.connection,
        cause: error,
      );
    }
    if (socket.protocol != rpcWebSocketSubprotocol) {
      await socket.close(
        rpcWebSocketProtocolError,
        'Unsupported WebSocket subprotocol.',
      );
      throw const RpcClientException(
        'WebSocket server did not negotiate $rpcWebSocketSubprotocol.',
        kind: RpcClientErrorKind.invalidResponse,
      );
    }
    return socket;
  }

  /// Sends [token] as the first message on [socket], or closes it when that
  /// fails.
  static Future<void> _authenticate(
    RpcWebSocketChannel socket,
    RpcWebSocketFrameCodec codec,
    String token,
  ) async {
    try {
      socket.sendText(codec.encode(RpcWebSocketAuthFrame(token)));
    } on Object {
      await socket.close(rpcWebSocketNormalClosure, 'Client closed.');
      rethrow;
    }
  }

  static RpcClientException _asClientException(
    Object error,
    RpcClientErrorKind kind,
  ) => error is RpcClientException
      ? error
      : RpcClientException('$error', kind: kind, cause: error);

  static const _closedTransport = RpcClientException(
    'WebSocket RPC transport is closed.',
    kind: RpcClientErrorKind.closed,
  );
}

sealed class _PendingClientCall {
  _PendingClientCall(this.request);

  final RpcRequest request;

  /// Whether the call frame went out on the current connection.
  var sent = false;

  void fail(Object error);
}

final class _PendingUnaryCall extends _PendingClientCall {
  _PendingUnaryCall(super.request);

  final completer = Completer<Object?>();

  @override
  void fail(Object error) {
    if (!completer.isCompleted) completer.completeError(error);
  }
}

final class _PendingStreamCall extends _PendingClientCall {
  _PendingStreamCall(super.request, this.controller);

  final StreamController<Object?> controller;

  /// Whether any event reached the subscriber.
  var delivered = false;

  /// The cursor of the last delivered event, when the stream is resumable.
  String? lastCursor;

  @override
  void fail(Object error) {
    if (!controller.isClosed) {
      controller.addError(error);
      unawaited(controller.close());
    }
  }
}

/// A client-stream or bidirectional call: its outputs, and the inputs it
/// sends as the server grants credits.
final class _PendingInputStreamCall extends _PendingClientCall {
  _PendingInputStreamCall(
    super.request,
    this.controller, {
    required this.inputs,
    required this.kind,
  });

  final StreamController<Object?> controller;
  final Stream<Object?> inputs;
  final RpcWebSocketCallKind kind;

  /// Inputs the server still accepts before its next `pull`.
  var credits = 0;
  StreamSubscription<Object?>? inputSubscription;

  /// Whether [inputs] ended and the `end` frame went out.
  var inputsDone = false;

  /// Stops reading [inputs]. The server has what it needs, or the call is
  /// over.
  Future<void> stopInputs() async {
    final subscription = inputSubscription;
    inputSubscription = null;
    inputsDone = true;
    await subscription?.cancel();
  }

  /// Ends the call, after emitting [result] for a client stream.
  void finish([Object? result]) {
    unawaited(stopInputs());
    if (controller.isClosed) return;
    if (kind == RpcWebSocketCallKind.clientStream) controller.add(result);
    unawaited(controller.close());
  }

  @override
  void fail(Object error) {
    unawaited(stopInputs());
    if (!controller.isClosed) {
      controller.addError(error);
      unawaited(controller.close());
    }
  }
}
