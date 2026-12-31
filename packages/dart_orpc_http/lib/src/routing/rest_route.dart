import 'dart:async';

import 'package:dart_orpc_core/dart_orpc_core.dart';

import '../message/rpc_http_request.dart';
import '../message/rpc_http_response.dart';

typedef RestRouteHandler = FutureOr<Object?> Function(
  RpcContext context,
  RpcHttpRequest request,
  Map<String, String> pathParameters,
);
typedef RestStreamRouteHandler = Stream<Object?> Function(
  RpcContext context,
  RpcHttpRequest request,
  Map<String, String> pathParameters,
);

/// Answers a request to an [RpcHttpRoute]. The context carries the app's
/// bindings, what middleware bound and the app's [RpcInvoker], so a handler
/// can call procedures with `context.invoke`.
typedef RpcHttpRouteHandler = FutureOr<RpcHttpResponse> Function(
  RpcContext context,
  RpcHttpRequest request,
  Map<String, String> pathParameters,
);

/// Decodes and validates the input DTO of a REST request.
typedef RestInputDecoder<I> = I Function(
  RpcHttpRequest request,
  Map<String, String> pathParameters,
);

/// Answers a REST request whose input DTO was decoded before the guards ran.
typedef RestInputRouteHandler<I> = FutureOr<Object?> Function(
  RpcContext context,
  RpcHttpRequest request,
  Map<String, String> pathParameters,
  I input,
);

/// The stream form of [RestInputRouteHandler].
typedef RestInputStreamRouteHandler<I> = Stream<Object?> Function(
  RpcContext context,
  RpcHttpRequest request,
  Map<String, String> pathParameters,
  I input,
);

sealed class RegisteredRestRoute {
  const RegisteredRestRoute({
    required this.method,
    required this.path,
    this.metadata,
    this.guards = const [],
    this.decodeInput,
  });

  final String method;
  final String path;
  final ProcedureMetadata? metadata;
  final List<RpcGuard> guards;

  /// Decodes the input the guards see, or null when the route has no input
  /// DTO. See [RestUnaryRoute.withInput].
  final RestInputDecoder<Object?>? decodeInput;
}

final class RestUnaryRoute extends RegisteredRestRoute {
  const RestUnaryRoute({
    required super.method,
    required super.path,
    required this.handler,
    super.metadata,
    super.guards,
  }) : inputHandler = null;

  RestUnaryRoute._withInput({
    required super.method,
    required super.path,
    required RestInputDecoder<Object?> super.decodeInput,
    required RestInputRouteHandler<Object?> this.inputHandler,
    super.metadata,
    super.guards,
  }) : handler = ((context, request, pathParameters) => inputHandler(
         context,
         request,
         pathParameters,
         decodeInput(request, pathParameters),
       ));

  /// A route whose input DTO is decoded before its [guards] run, so they see
  /// it as `RpcGuardContext.input`, as they do over RPC. An input that does
  /// not decode is refused before the guards, also as over RPC.
  static RestUnaryRoute withInput<I>({
    required String method,
    required String path,
    required RestInputDecoder<I> decodeInput,
    required RestInputRouteHandler<I> handler,
    ProcedureMetadata? metadata,
    List<RpcGuard> guards = const [],
  }) => RestUnaryRoute._withInput(
    method: method,
    path: path,
    decodeInput: decodeInput,
    inputHandler: (context, request, pathParameters, input) =>
        handler(context, request, pathParameters, input as I),
    metadata: metadata,
    guards: guards,
  );

  final RestRouteHandler handler;

  /// [handler] with the input [decodeInput] returned, when there is one.
  final RestInputRouteHandler<Object?>? inputHandler;
}

/// A route that streams a procedure's events as server-sent events, on
/// `GET` (input from the path, query and headers) or `POST` (input in the
/// body).
final class RestStreamRoute extends RegisteredRestRoute {
  const RestStreamRoute({
    super.method = 'GET',
    required super.path,
    required this.handler,
    super.metadata,
    super.guards,
  }) : inputHandler = null,
       assert(
         method == 'GET' || method == 'POST',
         'SSE routes use GET or POST.',
       );

  RestStreamRoute._withInput({
    required super.method,
    required super.path,
    required RestInputDecoder<Object?> super.decodeInput,
    required RestInputStreamRouteHandler<Object?> this.inputHandler,
    super.metadata,
    super.guards,
  }) : handler = ((context, request, pathParameters) => inputHandler(
         context,
         request,
         pathParameters,
         decodeInput(request, pathParameters),
       )),
       assert(
         method == 'GET' || method == 'POST',
         'SSE routes use GET or POST.',
       );

  /// The stream form of [RestUnaryRoute.withInput].
  static RestStreamRoute withInput<I>({
    String method = 'GET',
    required String path,
    required RestInputDecoder<I> decodeInput,
    required RestInputStreamRouteHandler<I> handler,
    ProcedureMetadata? metadata,
    List<RpcGuard> guards = const [],
  }) => RestStreamRoute._withInput(
    method: method,
    path: path,
    decodeInput: decodeInput,
    inputHandler: (context, request, pathParameters, input) =>
        handler(context, request, pathParameters, input as I),
    metadata: metadata,
    guards: guards,
  );

  final RestStreamRouteHandler handler;

  /// [handler] with the input [decodeInput] returned, when there is one.
  final RestInputStreamRouteHandler<Object?>? inputHandler;
}

typedef RestRoute = RestUnaryRoute;

/// A hand-written HTTP endpoint outside the procedure contract, such as a
/// webhook receiver or an MCP endpoint: its handler answers with an
/// [RpcHttpResponse] directly.
///
/// It is routed with the generated REST routes, so `:name` path segments
/// become path parameters, a known path with another method answers `405`
/// with `Allow`, a GET route answers HEAD, and a route that repeats another's
/// method and path fails app construction. Middleware, CORS, rate limits,
/// metrics, `onError` and `mapError` apply as to any request; an error the
/// handler throws becomes the RPC error envelope. It is not a procedure: it
/// has no guards, no OpenAPI entry and no client method, so authenticate in
/// the handler or in middleware. Its path follows the same
/// [RestRouteTemplate] grammar as generated routes, so an invalid path throws
/// a [RestRouteTemplateException] when the app is built.
final class RpcHttpRoute extends RegisteredRestRoute {
  const RpcHttpRoute({
    required super.method,
    required super.path,
    required this.handler,
  });

  const RpcHttpRoute.get(String path, RpcHttpRouteHandler handler)
    : this(method: 'GET', path: path, handler: handler);

  const RpcHttpRoute.post(String path, RpcHttpRouteHandler handler)
    : this(method: 'POST', path: path, handler: handler);

  const RpcHttpRoute.put(String path, RpcHttpRouteHandler handler)
    : this(method: 'PUT', path: path, handler: handler);

  const RpcHttpRoute.patch(String path, RpcHttpRouteHandler handler)
    : this(method: 'PATCH', path: path, handler: handler);

  const RpcHttpRoute.delete(String path, RpcHttpRouteHandler handler)
    : this(method: 'DELETE', path: path, handler: handler);

  final RpcHttpRouteHandler handler;
}
