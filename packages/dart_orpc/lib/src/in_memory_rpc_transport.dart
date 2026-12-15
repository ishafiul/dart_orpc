import 'dart:async';
import 'dart:convert';

import 'package:dart_orpc_client/dart_orpc_client.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';

/// A client transport that calls an [RpcHttpApp] in the same isolate,
/// without a socket, for application tests:
///
/// ```dart
/// final app = await const TodoModule().buildRpcApp(appDatabase: database);
/// final client = const TodoModule().createClient(
///   transports: RpcClientTransports.duplex(
///     InMemoryRpcTransport(app, headers: {'authorization': 'Bearer $token'}),
///   ),
/// );
/// expect(await client.todo.list(), isEmpty);
/// ```
///
/// A unary call goes through the app's handler as `POST /rpc` (middleware,
/// context factory, guards, validation, error mapping and encoding), so it
/// answers as a real HTTP call does. A stream call runs the procedure with
/// the context a WebSocket connection gets, and so do client-stream and
/// bidirectional calls. Requests, streamed inputs, results and stream events
/// are encoded to JSON and back, so a value that would not survive the wire
/// fails here too.
///
/// What only a socket does is skipped: request IDs, CORS, rate limiting,
/// compression, body size limits and `onComplete`.
final class InMemoryRpcTransport
    implements
        RpcDuplexTransport,
        RpcInputStreamTransport,
        RpcUnaryTransportWithOptions,
        RpcStreamTransportWithOptions {
  InMemoryRpcTransport(
    this.app, {
    Map<String, String> headers = const {},
    this.bearerTokenProvider,
  }) : _headers = Map.unmodifiable(headers);

  /// The app under test. It does not need to listen.
  final RpcHttpApp app;
  final Map<String, String> _headers;

  /// Called before each call, like [HttpRpcTransport.bearerTokenProvider].
  final RpcBearerTokenProvider? bearerTokenProvider;

  @override
  Future<Object?> send(RpcRequest request) => sendWithOptions(request);

  @override
  Future<Object?> sendWithOptions(
    RpcRequest request, {
    RpcCallOptions? options,
  }) async {
    late final RpcHttpRequest httpRequest;
    httpRequest = RpcHttpRequest(
      method: 'POST',
      path: '/rpc',
      onError: (error, stackTrace) =>
          _report(httpRequest, error, stackTrace, request.method),
      headers: {
        'content-type': 'application/json; charset=utf-8',
        'accept': 'application/json',
        ...await _callHeaders(options),
      },
      bodyBytes: utf8.encode(
        jsonEncode({
          'method': request.method,
          if (request.input != null) 'input': request.input,
        }),
      ),
    );
    return _result(await app.handler(httpRequest));
  }

  @override
  Stream<Object?> subscribe(RpcRequest request) =>
      subscribeWithOptions(request);

  @override
  Stream<Object?> subscribeWithOptions(
    RpcRequest request, {
    RpcCallOptions? options,
  }) => _open(
    request.method,
    options,
    (context) => app.procedures.dispatchStream(context, _overTheWire(request)),
  );

  @override
  Stream<Object?> clientStream(String method, Stream<Object?> inputs) =>
      _openInputStream(method, inputs, RpcProcedureKind.clientStream);

  @override
  Stream<Object?> bidiStream(String method, Stream<Object?> inputs) =>
      _openInputStream(method, inputs, RpcProcedureKind.bidiStream);

  /// Checks the procedure's kind as the WebSocket server does, then streams
  /// [inputs] to it. The handler pulls them, so a slow one pauses [inputs].
  Stream<Object?> _openInputStream(
    String method,
    Stream<Object?> inputs,
    RpcProcedureKind kind,
  ) {
    final actual = app.procedures.metadataOf(method)?.kind;
    if (actual != null && actual != kind) {
      return Stream.error(
        _roundTripError(
          RpcException.badRequest(
            'RPC method "$method" is a ${actual.name} procedure, not a '
            '${kind.name} one.',
          ),
        ),
      );
    }
    return _open(
      method,
      null,
      (context) => app.procedures.dispatchInputStream(
        context,
        method,
        inputs.map(_roundTrip),
      ),
    );
  }

  /// Runs [dispatch] with a WebSocket-like context and relays its events.
  Stream<Object?> _open(
    String method,
    RpcCallOptions? options,
    Stream<Object?> Function(RpcContext context) dispatch,
  ) {
    final cancellation = RpcCancellationSource();
    StreamSubscription<Object?>? events;
    late final StreamController<Object?> controller;

    Future<void> start() async {
      try {
        final httpRequest = RpcHttpRequest(
          method: 'POST',
          path: '/rpc',
          headers: await _callHeaders(options),
          cancellation: cancellation.signal,
        );
        final context = await _streamContext(httpRequest, cancellation);
        if (controller.isClosed) return;
        events = dispatch(context).listen(
          (event) => controller.add(_roundTrip(event)),
          onError: (Object error, StackTrace stackTrace) =>
              _fail(controller, error, stackTrace, method),
          onDone: controller.close,
        );
      } on Object catch (error, stackTrace) {
        _fail(controller, error, stackTrace, method);
        await controller.close();
      }
    }

    controller = StreamController<Object?>(
      onListen: () => unawaited(start()),
      onPause: () => events?.pause(),
      onResume: () => events?.resume(),
      onCancel: () async {
        cancellation.cancel();
        await events?.cancel();
      },
    );
    return controller.stream;
  }

  /// The context a WebSocket call gets: the app's bindings and invoker, its
  /// error mapper and its context factory.
  Future<RpcContext> _streamContext(
    RpcHttpRequest request,
    RpcCancellationSource cancellation,
  ) async {
    var bindings = app.bindings.withValue(rpcInvokerKey, app.invoker);
    if (app.serverOptions.mapError case final mapError?) {
      bindings = bindings.withValue(rpcErrorMapperKey, mapError);
    }
    final custom = await app.contextFactory?.call(request);
    return custom == null
        ? RpcContext(
            headers: request.headers,
            httpMethod: request.method,
            path: request.path,
            bindings: bindings,
            cancellation: cancellation.signal,
          )
        : custom.copyWith(
            bindings: bindings.merge(custom.bindings),
            cancellation: cancellation.signal,
          );
  }

  /// Sends [error] to the subscriber as a client would see it, and reports
  /// what a client cannot see to the app's `onError`, as WebSocket does.
  void _fail(
    StreamController<Object?> controller,
    Object error,
    StackTrace stackTrace,
    String method,
  ) {
    if (error is! RpcException || error.diagnostic != null) {
      _report(
        const RpcHttpRequest(method: 'POST', path: '/rpc'),
        error,
        stackTrace,
        method,
      );
    }
    if (controller.isClosed) return;
    final sent = toRpcException(
      error,
      stackTrace,
      mapError: app.serverOptions.mapError,
    );
    controller.addError(_roundTripError(sent), stackTrace);
  }

  /// Passes [error] to the app's `onError`, as the HTTP server does.
  void _report(
    RpcHttpRequest request,
    Object error,
    StackTrace stackTrace,
    String method,
  ) {
    try {
      app.serverOptions.onError?.call(
        RpcHttpErrorEvent(
          request: request,
          error: error,
          stackTrace: stackTrace,
          rpcMethod: method,
        ),
      );
    } on Object {
      // A failing hook must not hide the call's error.
    }
  }

  Future<Map<String, String>> _callHeaders(RpcCallOptions? options) async {
    final token = await bearerTokenProvider?.call();
    final headers = <String, String>{
      for (final entry in _headers.entries)
        entry.key.toLowerCase(): entry.value,
      if (token != null) 'authorization': 'Bearer $token',
      for (final entry
          in options?.headers.entries ?? const <MapEntry<String, String>>[])
        entry.key.toLowerCase(): entry.value,
    };
    if (options?.bearerToken case final token?) {
      headers['authorization'] = 'Bearer $token';
    }
    return headers;
  }

  static RpcRequest _overTheWire(RpcRequest request) =>
      RpcRequest(method: request.method, input: _roundTrip(request.input));

  static Object? _roundTrip(Object? value) =>
      value == null ? null : jsonDecode(jsonEncode(value));

  /// [error] as the client decodes it from the wire: code, message and
  /// details, without server-only fields such as `diagnostic`.
  static RpcException _roundTripError(RpcException error) => _decodeError(
    _roundTrip(encodeRpcError(error).json),
    statusCode: error.code.statusCode,
  );

  static Object? _result(RpcHttpResponse response) {
    final body = response.body;
    final Object? decoded = jsonDecode(
      body is List<int> ? utf8.decode(body) : '$body',
    );
    if (decoded is Map<String, Object?> && decoded.containsKey('error')) {
      throw _decodeError(decoded, statusCode: response.statusCode);
    }
    if (decoded is! Map<String, Object?> || !decoded.containsKey('data')) {
      throw RpcClientException(
        'In-memory RPC response was not an RPC envelope: $decoded',
        kind: RpcClientErrorKind.invalidResponse,
        statusCode: response.statusCode,
      );
    }
    return decoded['data'];
  }

  static RpcException _decodeError(
    Object? envelope, {
    required int statusCode,
  }) {
    if (envelope case {
      'error': {'code': final String code, 'message': final String message},
    }) {
      final details = (envelope['error']! as Map<String, Object?>)['details'];
      final parsed = RpcErrorCode.tryFromWire(code, statusCode: statusCode);
      if (parsed != null) {
        return RpcException(
          code: parsed,
          message: message,
          details: details is Map<String, Object?> ? details : null,
        );
      }
    }
    throw RpcClientException(
      'In-memory RPC error was malformed: $envelope',
      kind: RpcClientErrorKind.invalidResponse,
    );
  }
}
