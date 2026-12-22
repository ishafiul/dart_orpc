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

sealed class RegisteredRestRoute {
  const RegisteredRestRoute({
    required this.method,
    required this.path,
    this.metadata,
    this.guards = const [],
  });

  final String method;
  final String path;
  final ProcedureMetadata? metadata;
  final List<RpcGuard> guards;
}

final class RestUnaryRoute extends RegisteredRestRoute {
  const RestUnaryRoute({
    required super.method,
    required super.path,
    required this.handler,
    super.metadata,
    super.guards,
  });

  final RestRouteHandler handler;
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
  }) : assert(
         method == 'GET' || method == 'POST',
         'SSE routes use GET or POST.',
       );

  final RestStreamRouteHandler handler;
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
