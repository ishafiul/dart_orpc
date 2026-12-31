import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dart_orpc_client/dart_orpc_client.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:rust_http/rust_http.dart';

typedef RpcWebSocketConnectionAuthorizer = FutureOr<void> Function(
  RpcContext context,
);

final class RpcWebSocketServerOptions {
  const RpcWebSocketServerOptions({
    this.path = '/rpc/ws',
    this.maxFrameBytes = 1024 * 1024,
    this.maxActiveCallsPerConnection = 128,
    this.maxBufferedFramesPerCall = 64,
    this.maxBufferedBytesPerCall = 1024 * 1024,
    this.maxBufferedFramesPerConnection = 512,
    this.maxBufferedBytesPerConnection = 8 * 1024 * 1024,
    this.maxBufferedInputBytesPerConnection = 32 * 1024 * 1024,
    this.maxConnections = 10000,
    this.maxConnectionsPerClient,
    this.clientKey,
    this.pingInterval = const Duration(seconds: 30),
    this.inputWindow = 16,
    this.authorize,
    this.acceptBearerTokens = false,
  }) : assert(maxFrameBytes > 0),
       assert(inputWindow > 0),
       assert(maxActiveCallsPerConnection > 0),
       assert(maxBufferedFramesPerCall > 0),
       assert(maxBufferedBytesPerCall > 0),
       assert(maxBufferedFramesPerConnection > 0),
       assert(maxBufferedBytesPerConnection > 0),
       assert(maxBufferedInputBytesPerConnection > 0),
       assert(maxConnections > 0),
       assert(maxConnectionsPerClient == null || maxConnectionsPerClient > 0);

  final String path;
  final int maxFrameBytes;

  /// How many calls one connection may run. A unary call counts until its
  /// handler ends, even if the client cancels it, so handlers should watch
  /// `context.cancellation`. Cancelled streams of every kind that are slow to
  /// stop have a limit of their own, 1024 together. A handler that only waits
  /// for its next input counts as stopped.
  final int maxActiveCallsPerConnection;

  final int maxBufferedFramesPerCall;
  final int maxBufferedBytesPerCall;
  final int maxBufferedFramesPerConnection;
  final int maxBufferedBytesPerConnection;

  /// The most bytes of streamed inputs one connection may have waiting for
  /// its handlers, all calls together. The server asks for fewer inputs at a
  /// time as calls share it; a call that goes over it fails with
  /// `RESOURCE_EXHAUSTED`. A single frame always fits.
  final int maxBufferedInputBytesPerConnection;

  final int maxConnections;

  /// The most connections one client may have open; more get
  /// `503 UNAVAILABLE`. Null, the default, means no limit.
  ///
  /// A client is what [clientKey] says, by default its address. Behind a
  /// reverse proxy all clients share the proxy's address, so set [clientKey]
  /// there.
  final int? maxConnectionsPerClient;

  /// The client an upgrade request counts against for
  /// [maxConnectionsPerClient], such as a header a trusted proxy sets.
  /// Defaults to the peer address, IPv6 peers grouped by their /64 prefix.
  final String Function(HttpRequest request, RpcContext context)? clientKey;

  final Duration pingInterval;

  /// How many inputs a client may send ahead of the handler on a
  /// client-stream or bidirectional call. The server grants this many with a
  /// `pull` frame, and grants more as the handler reads them, so a slow
  /// handler slows the client instead of filling server memory. It grants
  /// fewer when they might not fit [maxBufferedInputBytesPerConnection].
  final int inputWindow;

  /// Checks the upgrade request. It runs before the client can send a token
  /// in a message, so it cannot see one [acceptBearerTokens] lets in.
  final RpcWebSocketConnectionAuthorizer? authorize;

  /// Whether a client may send its bearer token in a message after
  /// connecting, as a browser must; it cannot send headers with the upgrade.
  ///
  /// The token becomes the `Authorization: Bearer` header of the
  /// connection's later calls, so guards read it as on any call. It replaces
  /// the header of the upgrade, so leave this off when the app trusts that
  /// header without verifying it because a proxy did.
  final bool acceptBearerTokens;
}

final class RpcWebSocketUpgradeHandler
    implements RpcHttpUpgradeHandler, RpcHttpEndpointDescriptor {
  RpcWebSocketUpgradeHandler({
    required this.procedures,
    this.options = const RpcWebSocketServerOptions(),
    this.observer,
  }) : _codec = RpcWebSocketFrameCodec(maxFrameBytes: options.maxFrameBytes);

  final RpcProcedureRegistry procedures;
  final RpcWebSocketServerOptions options;

  /// Observes every call on every connection. See [RpcObserver].
  final RpcObserver? observer;
  final RpcWebSocketFrameCodec _codec;
  final Set<_RpcWebSocketConnection> _connections = {};

  /// Upgrades between the limit check and their connection. They hold a slot,
  /// as many could otherwise pass the check at once.
  int _upgrading = 0;

  /// Connections by client, upgrades included, when they are limited.
  final Map<String, int> _byClient = {};
  bool _accepting = true;

  int get activeConnections => _connections.length;

  @override
  String get endpointName => 'websocket';

  @override
  String get endpointScheme => 'ws';

  @override
  String get endpointPath => options.path;

  /// Takes WebSocket upgrades on [RpcWebSocketServerOptions.path] that
  /// `rust_http` serves, which is every request of an `RpcHttpApp`. Other
  /// requests are not handled.
  @override
  bool canHandle(HttpRequest request) {
    return request is RustHttpRequest &&
        request.isWebSocketUpgrade &&
        _normalizePath(request.uri.path) == _normalizePath(options.path);
  }

  @override
  Future<void> handle(
    HttpRequest request,
    RpcContext context,
    RpcUpgradeErrorReporter reportError,
  ) async {
    if (request is! RustHttpRequest) {
      throw ArgumentError.value(
        request,
        'request',
        'must be served by rust_http; see canHandle',
      );
    }
    if (!_accepting) {
      await _reject(request, HttpStatus.serviceUnavailable, 'Server draining.');
      return;
    }
    if (_connections.length + _upgrading >= options.maxConnections) {
      await _reject(
        request,
        HttpStatus.serviceUnavailable,
        'WebSocket connection limit reached.',
      );
      return;
    }

    final requestedProtocols = request.headers
        .value('sec-websocket-protocol')
        ?.split(',')
        .map((value) => value.trim())
        .toSet();
    if (requestedProtocols == null ||
        !requestedProtocols.contains(rpcWebSocketSubprotocol)) {
      await _reject(
        request,
        HttpStatus.upgradeRequired,
        'WebSocket subprotocol $rpcWebSocketSubprotocol is required.',
      );
      return;
    }

    final perClient = options.maxConnectionsPerClient;
    if (perClient == null) return _connect(request, context, reportError);
    final client =
        options.clientKey?.call(request, context) ??
        peerAddressKey(request.connectionInfo.remoteAddress.address);
    final open = _byClient[client] ?? 0;
    if (open >= perClient) {
      await _reject(
        request,
        HttpStatus.serviceUnavailable,
        'WebSocket connection limit of this client reached.',
      );
      return;
    }
    _byClient[client] = open + 1;
    try {
      await _connect(request, context, reportError);
    } finally {
      final left = _byClient[client]! - 1;
      if (left == 0) {
        _byClient.remove(client);
      } else {
        _byClient[client] = left;
      }
    }
  }

  /// Upgrades [request] and serves its connection until it closes.
  Future<void> _connect(
    RustHttpRequest request,
    RpcContext context,
    RpcUpgradeErrorReporter reportError,
  ) async {
    final WebSocket? socket;
    _upgrading++;
    try {
      socket = await _authorizeAndUpgrade(request, context);
    } finally {
      _upgrading--;
    }
    if (socket == null) {
      return;
    }
    socket.pingInterval = options.pingInterval;

    final remoteAddress = request.connectionInfo.remoteAddress.address;
    final connection = _RpcWebSocketConnection(
      socket: socket,
      procedures: procedures,
      // The upgrade request, which the peer's address would be read from, is
      // gone once the connection runs.
      baseContext: context.binding(rpcPeerKey)?.address == null
          ? context.copyWith(
              bindings: context.bindings.withValue(
                rpcPeerKey,
                RpcPeer(remoteAddress),
              ),
            )
          : context,
      codec: _codec,
      options: options,
      reportError: reportError,
      observer: observer,
      remoteAddress: remoteAddress,
    );
    _connections.add(connection);
    if (!_accepting) {
      // [close] ran since the last check and did not see this connection.
      unawaited(
        connection.close(WebSocketStatus.goingAway, 'Server shutting down.'),
      );
    }
    try {
      await connection.run();
    } finally {
      _connections.remove(connection);
    }
  }

  /// The socket of [request], or null when it was refused.
  Future<WebSocket?> _authorizeAndUpgrade(
    RustHttpRequest request,
    RpcContext context,
  ) async {
    try {
      await options.authorize?.call(context);
    } on RpcException catch (error) {
      await _reject(request, error.statusCode, error.message, code: error.code);
      return null;
    }
    if (!_accepting) {
      await _reject(request, HttpStatus.serviceUnavailable, 'Server draining.');
      return null;
    }
    return RustWebSocket.upgrade(
      request,
      protocol: rpcWebSocketSubprotocol,
      // The server refuses a larger message itself, closing with 1009,
      // instead of buffering it for the codec to refuse.
      maxMessageSize: options.maxFrameBytes,
    );
  }

  @override
  Future<void> close({required Duration gracePeriod}) async {
    _accepting = false;
    if (_connections.isEmpty) {
      return;
    }
    final connections = _connections.toList(growable: false);
    for (final connection in connections) {
      connection.beginDrain();
    }

    if (gracePeriod > Duration.zero) {
      final drained = await Future.any([
        Future.wait([for (final connection in connections) connection.done])
            .then((_) => true),
        Future<void>.delayed(gracePeriod).then((_) => false),
      ]);
      if (drained) {
        return;
      }
    }

    await Future.wait([
      for (final connection in _connections.toList(growable: false))
        connection.close(WebSocketStatus.goingAway, 'Server shutting down.'),
    ]);
  }

  static Future<void> _reject(
    HttpRequest request,
    int statusCode,
    String message, {
    RpcErrorCode? code,
  }) async {
    request.response
      ..statusCode = statusCode
      ..headers.contentType = ContentType.json
      ..write(
        jsonEncode(
          RpcException(
            code:
                code ??
                (statusCode == HttpStatus.serviceUnavailable
                    ? RpcErrorCode.unavailable
                    : RpcErrorCode.badRequest),
            message: message,
          ).toResponse().toJson(),
        ),
      );
    await request.response.close();
  }
}

final class _RpcWebSocketConnection {
  _RpcWebSocketConnection({
    required this.socket,
    required this.procedures,
    required RpcContext baseContext,
    required this.codec,
    required this.options,
    required this.reportError,
    required this.remoteAddress,
    this.observer,
  }) : _baseContext = baseContext,
       _writer = _BoundedWebSocketWriter(
         socket: socket,
         codec: codec,
         options: options,
       );

  final WebSocket socket;
  final RpcProcedureRegistry procedures;

  /// What each call's context starts from: the upgrade's, with the token the
  /// client sent since.
  RpcContext _baseContext;
  final RpcWebSocketFrameCodec codec;
  final RpcWebSocketServerOptions options;
  final RpcUpgradeErrorReporter reportError;

  /// The address of the direct peer.
  final String remoteAddress;
  final RpcObserver? observer;
  final _BoundedWebSocketWriter _writer;
  final Map<String, _ActiveServerCall> _calls = {};

  /// Unary calls the client cancelled whose handler still runs. They count as
  /// active, or calling and cancelling in a loop would run any number.
  final Set<_ActiveServerCall> _cancelledUnary = {};

  /// Streaming calls that ended and whose handler has not stopped. A stream
  /// stops at its next event, which a quiet one may not have for long, so
  /// they do not count as active.
  final Set<_ActiveServerCall> _stoppingStreams = {};
  static const _maxStoppingStreams = 1024;

  late final _InputBudget _inputBudget = _InputBudget(
    // One frame must fit, or a call could never go on.
    limit: max(
      options.maxBufferedInputBytesPerConnection,
      options.maxFrameBytes,
    ),
    window: options.inputWindow,
    maxInputBytes: options.maxFrameBytes,
  );

  final Completer<void> _done = Completer<void>();
  StreamSubscription<Object?>? _incoming;
  bool _closed = false;
  bool _acceptingCalls = true;

  Future<void> get done => _done.future;

  Future<void> run() async {
    _incoming = socket.listen(
      _onMessage,
      onError: (_, _) => _terminate(),
      onDone: () => _terminate(),
      cancelOnError: true,
    );
    await done;
  }

  void _onMessage(Object? message) {
    if (_closed) {
      return;
    }
    final RpcWebSocketFrame frame;
    try {
      frame = codec.decode(message);
    } on RpcWebSocketProtocolException catch (error) {
      unawaited(close(WebSocketStatus.protocolError, error.message));
      return;
    }

    switch (frame) {
      case RpcWebSocketCallFrame():
        _start(frame, isTooDeep: _isTooDeep(message));
      case RpcWebSocketAuthFrame(:final bearerToken):
        _authenticate(bearerToken);
      case RpcWebSocketCancelFrame(:final id):
        _cancel(id);
      case RpcWebSocketSendFrame(:final id, :final data):
        if (_isTooDeep(message)) {
          _failInputs(id, RpcException.badRequest(jsonNestedTooDeepMessage));
        } else {
          _receiveInput(id, data, _messageBytes(message));
        }
      case RpcWebSocketEndFrame(:final id):
        _endInputs(id);
      default:
        unawaited(
          close(
            WebSocketStatus.protocolError,
            'Client sent a server-only frame.',
          ),
        );
    }
  }

  /// Gives later calls [token]. Calls already running keep the context they
  /// started with.
  void _authenticate(String? token) {
    if (!options.acceptBearerTokens) {
      unawaited(
        close(
          WebSocketStatus.policyViolation,
          'Server does not accept tokens in messages (acceptBearerTokens).',
        ),
      );
      return;
    }
    _baseContext = _baseContext.copyWith(
      headers: {
        for (final MapEntry(:key, :value) in _baseContext.headers.entries)
          if (key.toLowerCase() != HttpHeaders.authorizationHeader) key: value,
        if (token != null) HttpHeaders.authorizationHeader: 'Bearer $token',
      },
    );
  }

  /// Whether the JSON of a call or input overflows the stack when it is
  /// validated or encoded again.
  static bool _isTooDeep(Object? message) =>
      message is String && isJsonNestedTooDeep(message.codeUnits);

  void _start(RpcWebSocketCallFrame frame, {required bool isTooDeep}) {
    if (!_acceptingCalls) {
      _sendError(
        frame.id,
        RpcException.cancelled('Server is shutting down.'),
        rpcMethod: frame.method,
      );
      return;
    }
    if (_calls.containsKey(frame.id)) {
      _rejectDuplicate(frame.id);
      return;
    }
    if (_calls.length + _cancelledUnary.length >=
            options.maxActiveCallsPerConnection ||
        _stoppingStreams.length >= _maxStoppingStreams) {
      _sendError(
        frame.id,
        RpcException.resourceExhausted(
          'The WebSocket connection has too many active RPC calls.',
        ),
        rpcMethod: frame.method,
      );
      return;
    }

    if (isTooDeep) {
      _sendError(
        frame.id,
        RpcException.badRequest(jsonNestedTooDeepMessage),
        rpcMethod: frame.method,
      );
      return;
    }

    final metadata = procedures.metadataOf(frame.method);
    final resumeAfter = frame.resumeAfter;
    if (resumeAfter != null &&
        metadata != null &&
        (frame.kind != RpcWebSocketCallKind.stream ||
            metadata.resumeCursorKey == null)) {
      _sendError(
        frame.id,
        RpcException.badRequest(
          'RPC method "${frame.method}" is not a resumable stream.',
        ),
        rpcMethod: frame.method,
      );
      return;
    }

    if (frame.kind.hasInputStream && metadata != null) {
      final expected = frame.kind == RpcWebSocketCallKind.clientStream
          ? RpcProcedureKind.clientStream
          : RpcProcedureKind.bidiStream;
      if (metadata.kind != expected) {
        _sendError(
          frame.id,
          RpcException.badRequest(
            'RPC method "${frame.method}" is a ${metadata.kind.name} '
            'procedure, not a ${expected.name} one.',
          ),
          rpcMethod: frame.method,
        );
        return;
      }
    }

    final call = _ActiveServerCall(
      method: frame.method,
      observation: _observe(frame),
      kind: frame.kind,
    );
    _calls[frame.id] = call;
    final context = _baseContext.copyWith(
      cancellation: call.cancellation.signal,
      bindings: resumeAfter == null
          ? null
          : _baseContext.bindings.withValue(rpcResumeCursorKey, resumeAfter),
    );
    final request = RpcRequest(method: frame.method, input: frame.input);

    void dispatch() {
      switch (frame.kind) {
        case RpcWebSocketCallKind.unary:
          unawaited(_runUnary(frame.id, call, context, request));
        case RpcWebSocketCallKind.stream:
          _runStream(
            frame.id,
            call,
            context,
            request,
            cursorKey: metadata?.resumeCursorKey,
          );
        case RpcWebSocketCallKind.clientStream:
        case RpcWebSocketCallKind.bidiStream:
          _runInputStream(frame, call, context);
      }
    }

    final observation = call.observation;
    if (observation == null) {
      dispatch();
    } else {
      runRpcCallObserved(observation, dispatch);
    }
  }

  RpcCallObservation? _observe(RpcWebSocketCallFrame frame) {
    final observer = this.observer;
    if (observer == null) {
      return null;
    }
    try {
      return observer.startCall(
        RpcObservedCallStart(
          transport: RpcTransportKind.webSocket,
          method: _baseContext.httpMethod,
          path: _baseContext.path,
          header: _baseContext.headerValue,
          requestId: _baseContext.binding(rpcRequestIdKey),
          remoteAddress: remoteAddress,
          rpcMethod: frame.method,
          callId: frame.id,
        ),
      );
    } on Object {
      return null;
    }
  }

  /// Whether [call] still runs as [id]. A cancelled call's handler may go on
  /// while the client uses the id for another call, which must not get what
  /// the first one sends.
  bool _isActive(String id, _ActiveServerCall call) =>
      identical(_calls[id], call);

  _ActiveServerCall? _removeCall(String id, {bool disconnected = false}) {
    final call = _calls.remove(id);
    call?.end(disconnected: disconnected);
    _dropInputs(call?.inputs);
    return call;
  }

  /// Forgets the inputs of an ended call that nothing read.
  void _dropInputs(_CallInputs? inputs) {
    if (inputs == null) return;
    _inputBudget.remove(inputs);
    inputs.drop();
  }

  /// Starts a client-stream or bidirectional call: grants inputs as the
  /// handler reads them and sends outputs as `result` (client stream) or `next` frames.
  void _runInputStream(
    RpcWebSocketCallFrame frame,
    _ActiveServerCall call,
    RpcContext context,
  ) {
    final id = frame.id;
    void grant() {
      if (!_isActive(id, call)) return;
      final count = _inputBudget.grant(call.inputs!);
      if (count > 0) _send(id, RpcWebSocketPullFrame(id: id, count: count));
    }

    // The first grant goes out when the handler starts reading, which is
    // after the guards pass, so a rejected call never asks for inputs.
    final inputs = call.inputs = _CallInputs(onListen: grant);
    _inputBudget.add(inputs);
    final consumed = inputs.controller.stream.map((input) {
      _inputBudget.release(inputs, input.bytes);
      grant();
      return input.data;
    });
    final outputs = procedures.dispatchInputStream(
      context,
      frame.method,
      consumed,
    );
    // A client stream emits its single result just before it ends.
    if (frame.kind == RpcWebSocketCallKind.clientStream) {
      _pump(
        id,
        call,
        frame.method,
        outputs.map((output) => RpcWebSocketResultFrame(id: id, data: output)),
      );
    } else {
      _pump(
        id,
        call,
        frame.method,
        outputs.map((output) => RpcWebSocketNextFrame(id: id, data: output)),
        completion: RpcWebSocketCompleteFrame(id),
      );
    }
  }

  /// Delivers the client's next input on call [id].
  ///
  /// A frame for a call that already ended is a normal race and is dropped.
  /// Sending to a call without an input stream, after `end`, or more than the
  /// server asked for or has room for fails the call.
  void _receiveInput(String id, Object? data, int bytes) {
    final call = _calls[id];
    if (call == null) return;
    final inputs = call.inputs;
    if (inputs == null || inputs.ended) {
      _failInputs(
        id,
        RpcException.badRequest(
          inputs == null
              ? 'RPC call "$id" does not take streamed inputs.'
              : 'RPC call "$id" got an input after its end.',
        ),
      );
      return;
    }
    if (inputs.credit == 0) {
      _failInputs(
        id,
        RpcException.resourceExhausted(
          'RPC call "$id" sent more inputs than the server granted.',
        ),
      );
      return;
    }
    if (!_inputBudget.reserve(inputs, bytes)) {
      _failInputs(
        id,
        RpcException.resourceExhausted(
          'The WebSocket connection has too many bytes of unread inputs.',
        ),
      );
      return;
    }
    inputs.controller.add((data: data, bytes: bytes));
  }

  void _endInputs(String id) {
    final call = _calls[id];
    if (call == null) return;
    final inputs = call.inputs;
    if (inputs == null || inputs.ended) {
      _failInputs(
        id,
        RpcException.badRequest('RPC call "$id" cannot end its inputs here.'),
      );
      return;
    }
    inputs.ended = true;
    unawaited(inputs.controller.close());
  }

  void _failInputs(String id, RpcException error) {
    final call = _calls[id];
    if (call == null) return;
    call.cancellation.cancel();
    _sendError(id, error);
    unawaited(_finish(id, call));
  }

  void _rejectDuplicate(String id) {
    _cancel(id);
    _sendError(
      id,
      RpcException.conflict('RPC call id "$id" is already active.'),
    );
  }

  Future<void> _runUnary(
    String id,
    _ActiveServerCall call,
    RpcContext context,
    RpcRequest request,
  ) async {
    try {
      final result = await procedures.dispatchUnary(context, request);
      if (_isActive(id, call) && !context.cancellation.isCancelled) {
        if (!_send(id, RpcWebSocketResultFrame(id: id, data: result))) {
          _sendError(
            id,
            RpcException.resourceExhausted(
              'RPC result exceeded the configured WebSocket buffer limit.',
            ),
            rpcMethod: request.method,
          );
        }
      }
    } on Object catch (error, stackTrace) {
      if (_isActive(id, call)) {
        _reportCallFailure(error, stackTrace, id, call);
        _sendError(
          id,
          _asRpcException(error, stackTrace),
          rpcMethod: request.method,
        );
      }
    } finally {
      _cancelledUnary.remove(call);
      if (_isActive(id, call)) {
        _removeCall(id);
      }
    }
  }

  void _runStream(
    String id,
    _ActiveServerCall call,
    RpcContext context,
    RpcRequest request, {
    String? cursorKey,
  }) {
    // A cursor failure is the procedure's bug; mapping it here routes the
    // StateError through onError like any other stream failure.
    _pump(
      id,
      call,
      request.method,
      procedures
          .dispatchStream(context, request)
          .map(
            (event) => RpcWebSocketNextFrame(
              id: id,
              data: event,
              cursor: cursorKey == null
                  ? null
                  : rpcStreamCursorOf(event, cursorKey),
            ),
          ),
      completion: RpcWebSocketCompleteFrame(id),
    );
  }

  /// Sends [frames] for call [id], pausing them while the writer is at
  /// capacity, then sends [completion] if given and finishes the call.
  ///
  /// A frame that can't be encoded, because it is over `maxFrameBytes` or
  /// holds something JSON has no form for, fails the call like an error of
  /// the procedure.
  void _pump(
    String id,
    _ActiveServerCall call,
    String method,
    Stream<RpcWebSocketFrame> frames, {
    RpcWebSocketFrame? completion,
  }) {
    void fail(Object error, StackTrace stackTrace) {
      if (_isActive(id, call)) {
        _reportCallFailure(error, stackTrace, id, call);
        _sendError(id, _asRpcException(error, stackTrace), rpcMethod: method);
        unawaited(_finish(id, call));
      }
    }

    call.subscription = frames.listen(
      (frame) {
        final bool sent;
        try {
          sent = _send(id, frame);
        } on Object catch (error, stackTrace) {
          fail(error, stackTrace);
          return;
        }
        if (!sent) {
          _overflow(id, call);
          return;
        }
        if (_writer.isConnectionAtCapacity) {
          _pauseStreams();
        } else if (_writer.isCallAtCapacity(id)) {
          call.subscription?.pause(_writer.whenCallDrained(id));
        }
      },
      onError: fail,
      onDone: () {
        if (_isActive(id, call)) {
          if (completion != null && !_send(id, completion)) {
            _sendError(
              id,
              RpcException.resourceExhausted(
                'RPC completion exceeded the configured WebSocket buffer limit.',
              ),
              rpcMethod: method,
            );
          }
          unawaited(_finish(id, call));
        }
      },
      cancelOnError: false,
    );
    // Its first event would not fit.
    if (_writer.isConnectionAtCapacity) {
      call.subscription?.pause(_writer.whenConnectionDrained);
    }
  }

  /// Pauses the outputs of every call until the client took what waits.
  void _pauseStreams() {
    final drained = _writer.whenConnectionDrained;
    for (final call in _calls.values) {
      call.subscription?.pause(drained);
    }
  }

  bool _send(String id, RpcWebSocketFrame frame) {
    return _writer.enqueue(id, frame);
  }

  /// Queues an error frame for [id]. Never throws.
  ///
  /// A frame over `maxFrameBytes` is retried without details, then with a
  /// short fixed message, always keeping the real code. If even that does not
  /// fit, the connection is closed with a policy violation.
  void _sendError(String id, RpcException error, {String? rpcMethod}) {
    _calls[id]?.failed = true;
    void report(Object failure, StackTrace stackTrace) =>
        reportError(failure, stackTrace, rpcMethod: rpcMethod, callId: id);

    var encoding = encodeRpcError(error);
    final detailsError = encoding.detailsError;
    if (detailsError != null) report(detailsError, encoding.detailsStackTrace!);

    var attempt = _tryEnqueueError(id, encoding);
    if (attempt case _Oversize(:final cause, :final stackTrace)
        when _hasDetails(encoding)) {
      report(
        RpcErrorDetailsEncodingException(exception: error, cause: cause),
        stackTrace,
      );
      encoding = encoding.withoutDetails();
      attempt = _tryEnqueueError(id, encoding);
    }
    if (attempt case _Oversize(:final cause, :final stackTrace)) {
      report(cause, stackTrace);
      attempt = _tryEnqueueError(
        id,
        encodeRpcError(
          RpcException(code: error.code, message: _oversizeErrorMessage),
        ),
      );
    }
    if (attempt is _Oversize) {
      unawaited(
        close(
          WebSocketStatus.policyViolation,
          'WebSocket error frame exceeds the configured size limit.',
        ),
      );
    } else if (attempt case _Queued(accepted: false)) {
      unawaited(
        close(
          WebSocketStatus.policyViolation,
          'WebSocket output buffer exhausted.',
        ),
      );
    }
  }

  static const _oversizeErrorMessage =
      'RPC error exceeded the WebSocket frame size limit.';

  static bool _hasDetails(RpcErrorEncoding encoding) =>
      (encoding.json['error'] as JsonObject).containsKey('details');

  _ErrorEnqueue _tryEnqueueError(String id, RpcErrorEncoding encoding) {
    try {
      return _Queued(_enqueueError(id, encoding));
    } on RpcWebSocketProtocolException catch (cause, stackTrace) {
      return _Oversize(cause, stackTrace);
    }
  }

  bool _enqueueError(String id, RpcErrorEncoding encoding) {
    final error = encoding.json['error'] as JsonObject;
    return _writer.enqueue(
      id,
      RpcWebSocketErrorFrame(
        id: id,
        error: RpcErrorBody(
          code: error['code'] as String,
          message: error['message'] as String,
          details: error['details'] as JsonObject?,
        ),
      ),
      bypassCallLimit: true,
    );
  }

  void _overflow(String id, _ActiveServerCall call) {
    if (!_isActive(id, call)) {
      return;
    }
    _sendError(
      id,
      RpcException.resourceExhausted(
        'RPC stream output exceeded the configured buffer limit.',
      ),
    );
    unawaited(_finish(id, call));
  }

  void _cancel(String id) {
    final call = _removeCall(id, disconnected: true);
    if (call == null) {
      return;
    }
    if (call.kind == RpcWebSocketCallKind.unary) {
      _cancelledUnary.add(call);
    }
    call.cancellation.cancel();
    unawaited(_stop(id, call));
  }

  Future<void> _finish(String id, _ActiveServerCall call) async {
    if (!_isActive(id, call)) {
      return;
    }
    _removeCall(id);
    call.cancellation.cancel();
    await _stop(id, call);
  }

  /// Ends every call because the connection is going away. It does not wait
  /// for their handlers, which may be waiting for an input themselves.
  void _stopAll() {
    final calls = Map.of(_calls);
    _calls.clear();
    for (final MapEntry(key: id, value: call) in calls.entries) {
      _dropInputs(call.inputs);
      call.cancellation.cancel();
      call.end(disconnected: true);
      unawaited(_stop(id, call));
    }
  }

  void beginDrain() {
    _acceptingCalls = false;
  }

  Future<void> close(int code, String reason) async {
    if (_closed) {
      return done;
    }
    _closed = true;
    await _incoming?.cancel();
    _stopAll();
    try {
      await _writer.close(code, _closeReason(reason));
    } on Object catch (error, stackTrace) {
      reportError(error, stackTrace);
    } finally {
      if (!_done.isCompleted) {
        _done.complete();
      }
    }
  }

  void _terminate() {
    if (_closed) {
      if (!_done.isCompleted) {
        _done.complete();
      }
      return;
    }
    _closed = true;
    _stopAll();
    _writer.dispose();
    if (!_done.isCompleted) {
      _done.complete();
    }
  }

  /// Reports failures that are hidden from the client: non-RPC errors sent
  /// as `INTERNAL_ERROR`, and [RpcException]s with a server-only
  /// `diagnostic`, such as output validation failures. Other explicit
  /// [RpcException]s reach the client as they are and are not reported.
  void _reportCallFailure(
    Object error,
    StackTrace stackTrace,
    String id,
    _ActiveServerCall call,
  ) {
    call.recordError(error, stackTrace);
    if (error is RpcException && error.diagnostic == null) return;
    reportError(error, stackTrace, rpcMethod: call.method, callId: id);
  }

  /// [error] for the client, mapped by the app's [RpcErrorMapper] from the
  /// connection context when it is not an [RpcException].
  RpcException _asRpcException(Object error, StackTrace stackTrace) =>
      toRpcException(
        error,
        stackTrace,
        mapError: _baseContext.binding(rpcErrorMapperKey),
      );

  /// Stops the stream of [call]. Never fails: an error its cleanup throws is
  /// the procedure's, so it is reported.
  Future<void> _stop(String id, _ActiveServerCall call) async {
    final subscription = call.subscription;
    if (call.kind != RpcWebSocketCallKind.unary) {
      _stoppingStreams.add(call);
    }
    try {
      subscription?.resume();
      await subscription?.cancel();
    } on Object catch (error, stackTrace) {
      if (error is RpcException && error.code == RpcErrorCode.cancelled) {
        return;
      }
      reportError(error, stackTrace, rpcMethod: call.method, callId: id);
    } finally {
      _stoppingStreams.remove(call);
    }
  }
}

/// Outcome of queueing an error frame.
sealed class _ErrorEnqueue {
  const _ErrorEnqueue();
}

/// The frame fit; [accepted] is false when the output buffer is full.
final class _Queued extends _ErrorEnqueue {
  const _Queued(this.accepted);

  final bool accepted;
}

/// The frame exceeded `maxFrameBytes`.
final class _Oversize extends _ErrorEnqueue {
  const _Oversize(this.cause, this.stackTrace);

  final RpcWebSocketProtocolException cause;
  final StackTrace stackTrace;
}

final class _ActiveServerCall {
  _ActiveServerCall({
    required this.method,
    required this.observation,
    required this.kind,
  }) : _watch = observation == null ? null : (Stopwatch()..start());

  final String method;
  final RpcCancellationSource cancellation = RpcCancellationSource();
  final RpcCallObservation? observation;
  final RpcWebSocketCallKind kind;
  final Stopwatch? _watch;
  StreamSubscription<Object?>? subscription;

  /// The client's inputs, on a client-stream or bidirectional call.
  _CallInputs? inputs;
  bool failed = false;
  bool _ended = false;

  void recordError(Object error, StackTrace stackTrace) {
    try {
      observation?.recordError(error, stackTrace);
    } on Object {
      return;
    }
  }

  void end({required bool disconnected}) {
    final observation = this.observation;
    final watch = _watch;
    if (_ended || observation == null || watch == null) {
      return;
    }
    _ended = true;
    try {
      observation.end(
        RpcObservedCallEnd(
          elapsed: watch.elapsed,
          streaming: kind != RpcWebSocketCallKind.unary,
          disconnected: disconnected,
          failed: failed,
        ),
      );
    } on Object {
      return;
    }
  }
}

final class _BoundedWebSocketWriter {
  _BoundedWebSocketWriter({
    required this.socket,
    required this.codec,
    required this.options,
  });

  final WebSocket socket;
  final RpcWebSocketFrameCodec codec;
  final RpcWebSocketServerOptions options;
  final Queue<_QueuedFrame> _queue = Queue<_QueuedFrame>();
  final Map<String, int> _callFrames = {};
  final Map<String, int> _callBytes = {};
  final Map<String, Completer<void>> _callDrained = {};
  Completer<void>? _connectionDrained;
  var _connectionBytes = 0;
  Future<void>? _draining;
  var _closed = false;

  /// How long [close] lets the client take what waits for it.
  static const _closeWait = Duration(seconds: 1);

  /// Queues [frame] for the client, or returns false when it does not fit.
  ///
  /// The limits are checked before the frame counts, so the last one that
  /// fits may pass them: its stream is paused only after it. Events of a
  /// stream also count toward the frame limit of the connection. Other
  /// frames do not, as their number is bound by the active calls, and
  /// refusing one because of a busy stream would fail an unrelated call.
  bool enqueue(
    String callId,
    RpcWebSocketFrame frame, {
    bool bypassCallLimit = false,
  }) {
    if (_closed) {
      return false;
    }
    final encoded = codec.encode(frame);
    final bytes = utf8.encode(encoded).length;
    final callFrames = _callFrames[callId] ?? 0;
    final callBytes = _callBytes[callId] ?? 0;
    if (!bypassCallLimit &&
        (callFrames >= options.maxBufferedFramesPerCall ||
            callBytes >= options.maxBufferedBytesPerCall ||
            bytes > options.maxBufferedBytesPerCall)) {
      return false;
    }
    if (_connectionBytes >= options.maxBufferedBytesPerConnection ||
        bytes > options.maxBufferedBytesPerConnection ||
        (frame is RpcWebSocketNextFrame &&
            _queue.length >= options.maxBufferedFramesPerConnection)) {
      return false;
    }

    _queue.add(_QueuedFrame(callId, encoded, bytes));
    _callFrames[callId] = callFrames + 1;
    _callBytes[callId] = callBytes + bytes;
    _connectionBytes += bytes;
    _callDrained.putIfAbsent(callId, Completer<void>.new);
    _connectionDrained ??= Completer<void>();
    _draining ??= _drain();
    return true;
  }

  Future<void> whenCallDrained(String callId) {
    if (!_callFrames.containsKey(callId)) {
      return Future<void>.value();
    }
    return (_callDrained[callId] ??= Completer<void>()).future;
  }

  bool isCallAtCapacity(String callId) {
    return (_callFrames[callId] ?? 0) >= options.maxBufferedFramesPerCall ||
        (_callBytes[callId] ?? 0) >= options.maxBufferedBytesPerCall;
  }

  bool get isConnectionAtCapacity =>
      _queue.length >= options.maxBufferedFramesPerConnection ||
      _connectionBytes >= options.maxBufferedBytesPerConnection;

  Future<void> get whenConnectionDrained =>
      _connectionDrained?.future ?? Future<void>.value();

  Future<void> _drain() async {
    // Let [_draining] be set first.
    await null;
    try {
      while (!_closed && _queue.isNotEmpty) {
        final item = _queue.removeFirst();
        try {
          await socket.addStream(Stream<Object>.value(item.payload));
        } finally {
          _connectionBytes -= item.bytes;
          _decrement(_callFrames, item.callId, 1);
          _decrement(_callBytes, item.callId, item.bytes);
          if (!_callFrames.containsKey(item.callId)) {
            _callDrained.remove(item.callId)?.complete();
          }
          if (_queue.isEmpty && _connectionBytes == 0) {
            _connectionDrained?.complete();
            _connectionDrained = null;
          }
        }
      }
    } on Object {
      dispose();
    } finally {
      _draining = null;
    }
  }

  /// Closes the socket after what waits for the client, unless it takes that
  /// too slowly.
  Future<void> close(int code, String reason) async {
    if (_closed) {
      return;
    }
    await _draining?.timeout(_closeWait, onTimeout: () {});
    dispose();
    await socket.close(code, reason);
  }

  void dispose() {
    _closed = true;
    _queue.clear();
    _callFrames.clear();
    _callBytes.clear();
    for (final signal in _callDrained.values) {
      if (!signal.isCompleted) {
        signal.complete();
      }
    }
    _callDrained.clear();
    if (!(_connectionDrained?.isCompleted ?? true)) {
      _connectionDrained?.complete();
    }
    _connectionDrained = null;
    _connectionBytes = 0;
  }

  static void _decrement(Map<String, int> values, String key, int amount) {
    final next = (values[key] ?? 0) - amount;
    if (next <= 0) {
      values.remove(key);
    } else {
      values[key] = next;
    }
  }
}

final class _QueuedFrame {
  const _QueuedFrame(this.callId, this.payload, this.bytes);

  final String callId;
  final String payload;
  final int bytes;
}

/// [text] cut to the 123 bytes of UTF-8 a close frame has for its reason. It
/// may quote what the client sent, so its length is up to the client.
String _closeReason(String text) {
  const limit = 123;
  final bytes = utf8.encode(text);
  if (bytes.length <= limit) {
    return text;
  }
  const ellipsis = '…';
  var end = limit - utf8.encode(ellipsis).length;
  bool isContinuationByte(int byte) => byte & 0xC0 == 0x80;
  while (isContinuationByte(bytes[end])) {
    end--;
  }
  return '${utf8.decode(bytes.sublist(0, end))}$ellipsis';
}

String _normalizePath(String path) {
  if (path.isEmpty) {
    return '/';
  }
  final normalized = path.startsWith('/') ? path : '/$path';
  if (normalized.length > 1 && normalized.endsWith('/')) {
    return normalized.substring(0, normalized.length - 1);
  }
  return normalized;
}

/// The size of [message] as the client sent it.
int _messageBytes(Object? message) => switch (message) {
  final String text => utf8.encode(text).length,
  final List<int> bytes => bytes.length,
  _ => 0,
};

/// An input of a call and the size of its frame.
typedef _Input = ({Object? data, int bytes});

/// The streamed inputs of one call that its handler has not read.
final class _CallInputs {
  _CallInputs({required void Function() onListen}) {
    controller = StreamController<_Input>(
      onListen: () {
        _listened = true;
        // The controller is in the middle of its `listen`.
        onListen();
      },
    );
  }

  late final StreamController<_Input> controller;
  bool _listened = false;

  /// Inputs the client may still send, as far as it was told.
  int credit = 0;

  /// Inputs that wait for the handler, and their bytes.
  int waiting = 0;
  int waitingBytes = 0;

  /// The largest input so far: what the next ones are expected to take.
  int largest = 0;
  bool ended = false;

  /// Lets go of what waits. The call is over, so nothing reads it any more.
  void drop() {
    if (!_listened) {
      _listened = true;
      unawaited(controller.stream.listen(null).cancel());
    }
    unawaited(controller.close());
  }
}

/// The bytes of unread inputs a connection may hold, shared by its calls.
///
/// A client only knows how many inputs it may send, not how large they may
/// be, so each call is granted as many as fit its share of half the limit at
/// the size it sends. That leaves room for calls that start later.
final class _InputBudget {
  _InputBudget({
    required this.limit,
    required this.window,
    required this.maxInputBytes,
  });

  final int limit;
  final int window;
  final int maxInputBytes;
  final Set<_CallInputs> _calls = {};
  int _used = 0;

  void add(_CallInputs inputs) => _calls.add(inputs);

  void remove(_CallInputs inputs) {
    if (!_calls.remove(inputs)) return;
    _used -= inputs.waitingBytes;
  }

  /// Counts an input of [bytes], or returns false when it does not fit.
  bool reserve(_CallInputs inputs, int bytes) {
    if (_used + bytes > limit) return false;
    _used += bytes;
    inputs
      ..waiting += 1
      ..waitingBytes += bytes
      ..largest = max(inputs.largest, bytes)
      ..credit -= 1;
    return true;
  }

  /// The handler took an input of [bytes].
  void release(_CallInputs inputs, int bytes) {
    inputs
      ..waiting -= 1
      ..waitingBytes -= bytes;
    if (_calls.contains(inputs)) _used -= bytes;
  }

  /// How many more inputs the client may send now, which it is then told.
  int grant(_CallInputs inputs) {
    if (inputs.ended) return 0;
    final share = limit ~/ 2 ~/ _calls.length;
    final expected = inputs.largest == 0 ? maxInputBytes : inputs.largest;
    final target = (share ~/ expected).clamp(1, window);
    final count = target - inputs.waiting - inputs.credit;
    // In batches of half a window, so pull frames stay rare.
    if (count < (target / 2).ceil()) return 0;
    inputs.credit += count;
    return count;
  }
}
