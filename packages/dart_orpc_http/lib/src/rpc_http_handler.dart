import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dart_orpc_core/dart_orpc_core.dart';

import 'media_type.dart';
import 'rest_values.dart';
import 'rpc_http_metrics.dart';
import 'rpc_observer.dart';

typedef RpcHttpHandler = Future<RpcHttpResponse> Function(
  RpcHttpRequest request,
);
typedef RpcHttpMiddleware = RpcHttpHandler Function(RpcHttpHandler next);

/// An [RpcHttpHandler] that answers without a Future when it can. Not
/// exported: the HTTP app calls it directly to skip a microtask per request.
typedef RpcHttpDispatch = FutureOr<RpcHttpResponse> Function(
  RpcHttpRequest request,
);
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
typedef RpcContextFactory = FutureOr<RpcContext> Function(
  RpcHttpRequest request,
);

/// Optional HTTP response control for an otherwise transport-neutral procedure.
/// Use context.binding(rpcHttpResponseKey) so WebSocket calls remain valid.
const rpcHttpResponseKey = RpcContextKey<RpcHttpResponseControl>(
  'dart_orpc.http.response',
);

final class RpcHttpResponseControl {
  int? statusCode;
  Map<String, String>? _headers;
  List<Cookie>? _cookies;

  /// Response headers to add. Created on first use.
  Map<String, String> get headers => _headers ??= {};

  /// Response cookies to add. Created on first use.
  List<Cookie> get cookies => _cookies ??= [];

  /// Whether a procedure changed nothing, so responses pass through as is.
  bool get _isUnused =>
      statusCode == null &&
      (_headers?.isEmpty ?? true) &&
      (_cookies?.isEmpty ?? true);

  RpcHttpResponse apply(RpcHttpResponse response) {
    final current = response.statusCode;
    if (_isUnused &&
        current >= 200 &&
        current <= 599 &&
        current != 204 &&
        current != 304) {
      return response;
    }
    final status = statusCode ?? response.statusCode;
    if (status < 200 || status > 599)
      throw StateError('Invalid HTTP response status.');
    final copy = response.copyWith(
      statusCode: status,
      headers: {...response.headers, ...headers},
      content: status == 204 || status == 304
          ? const RpcBufferedHttpBody(null)
          : null,
    );
    return switch (copy.content) {
      RpcBufferedHttpBody(:final value) => RpcHttpResponse(
        statusCode: copy.statusCode,
        headers: copy.headers,
        headerValues: copy.headerValues,
        cookies: [...copy.cookies, ...cookies],
        body: value,
      ),
      RpcStreamingHttpBody(:final chunks, :final flushEachChunk) =>
        RpcHttpResponse.streaming(
          statusCode: copy.statusCode,
          headers: copy.headers,
          headerValues: copy.headerValues,
          cookies: [...copy.cookies, ...cookies],
          body: chunks,
          flushEachChunk: flushEachChunk,
        ),
    };
  }
}

final class RpcHttpBasicAuth {
  const RpcHttpBasicAuth({
    required this.username,
    required this.password,
    this.realm = 'Restricted',
  });

  final String username;
  final String password;
  final String realm;
}

final class RpcHttpDocsOptions {
  const RpcHttpDocsOptions({
    this.openApiPath = '/openapi.json',
    this.docsPath = '/docs',
    this.title,
    this.html,
    this.basicAuth,
  });

  final String openApiPath;
  final String docsPath;
  final String? title;
  final String? html;
  final RpcHttpBasicAuth? basicAuth;
}

final class RpcHttpStaticOptions {
  const RpcHttpStaticOptions({
    this.path = '/',
    required this.directory,
    this.defaultDocument = 'index.html',
    this.cacheControl = 'no-cache',
  });

  final String path;
  final String directory;
  final String defaultDocument;

  /// Browser cache policy. Validators are checked on every request.
  final String cacheControl;
}

final class RpcHttpHealthOptions {
  const RpcHttpHealthOptions({
    this.path = '/health',
    this.check,
    this.livenessPath,
    this.readinessPath,
    this.readinessCheck,
    this.checkTimeout = const Duration(seconds: 5),
  });

  final String path;
  final FutureOr<bool> Function()? check;
  final String? livenessPath;
  final String? readinessPath;
  final FutureOr<bool> Function()? readinessCheck;
  final Duration checkTimeout;
}

final class RpcHttpMetricsOptions {
  const RpcHttpMetricsOptions({this.path = '/metrics'});

  final String path;
}

final class RpcHttpRequest {
  const RpcHttpRequest({
    required this.method,
    required this.path,
    this.headers = const {},
    this.queryParameters = const {},
    String body = '',
    List<int>? bodyBytes,
    this.queryParametersAll = const {},
    this.uri,
    String? remoteAddress,
    this.requestId,
    this.onError,
    this.cancellation = RpcCancellationSignal.none,
    this.bindings = const RpcContextBindings.empty(),
  }) : _body = body,
       _bodyBytes = bodyBytes,
       _remoteAddress = remoteAddress,
       _restRouting = null;

  RpcHttpRequest._lazyRemote({
    required this.method,
    required this.path,
    required this.headers,
    required this.queryParameters,
    required this.queryParametersAll,
    required this.uri,
    required _LazyRemoteAddress remoteAddress,
    required this.requestId,
    required this.onError,
    required this.cancellation,
  }) : bindings = const RpcContextBindings.empty(),
       _body = '',
       _bodyBytes = null,
       _remoteAddress = remoteAddress,
       _restRouting = null;

  RpcHttpRequest._withRouting(
    this._restRouting, {
    required RpcHttpRequest request,
    String? method,
    String? path,
    Map<String, String>? headers,
    Map<String, String>? queryParameters,
    Map<String, List<String>>? queryParametersAll,
    String? body,
    List<int>? bodyBytes,
    RpcContextBindings? bindings,
  }) : method = method ?? request.method,
       path = path ?? request.path,
       headers = headers ?? request.headers,
       queryParameters = queryParameters ?? request.queryParameters,
       queryParametersAll = queryParametersAll ?? request.queryParametersAll,
       _body = body ?? request._body,
       _bodyBytes = body != null ? null : bodyBytes ?? request._bodyBytes,
       uri = request.uri,
       _remoteAddress = request._remoteAddress,
       requestId = request.requestId,
       onError = request.onError,
       cancellation = request.cancellation,
       bindings = bindings ?? request.bindings;

  final _ResolvedRestRequest? _restRouting;

  final String method;

  /// The request path as received, still percent-encoded. To compare it with
  /// a route, use [decodedPath].
  final String path;

  /// [path] with each segment percent-decoded, as REST routes match it. A
  /// `/`, `%` or control character inside a segment stays encoded, so the
  /// segments are still the ones that were requested. [RpcContext.path] is
  /// this value.
  String get decodedPath => _decodedPath(path);
  final Map<String, String> headers;
  final Map<String, String> queryParameters;
  final String _body;
  final List<int>? _bodyBytes;

  /// UTF-8 text decoded on demand. Binary handlers can use [bodyBytes] directly.
  String get body {
    if (_bodyBytes == null) return _body;
    try {
      return utf8.decode(_bodyBytes);
    } on FormatException {
      throw RpcException.badRequest('Request body must be valid UTF-8.');
    }
  }

  List<int> get bodyBytes =>
      _bodyBytes ?? Uint8List.fromList(utf8.encode(_body)).asUnmodifiableView();

  /// Whether the request carries at least one body byte, whitespace
  /// included, without the copy [bodyBytes] can make.
  bool get _hasBody =>
      _bodyBytes != null ? _bodyBytes.isNotEmpty : _body.isNotEmpty;
  final Map<String, List<String>> queryParametersAll;
  final Uri? uri;

  /// The peer address, resolved on first read.
  String? get remoteAddress => switch (_remoteAddress) {
    final _LazyRemoteAddress lazy => lazy.value,
    final value => value as String?,
  };

  /// A `String?`, or a [_LazyRemoteAddress] for requests read from a socket.
  final Object? _remoteAddress;
  final String? requestId;

  /// Error observer supplied by the server. Middleware should preserve it when
  /// constructing replacement requests.
  final void Function(Object error, StackTrace stackTrace)? onError;
  Map<String, String> get cookies => Map.unmodifiable({
    for (final pair in (lookupRestHeader(headers, 'cookie') ?? '').split(';'))
      if (pair.indexOf('=') case final index when index > 0)
        pair.substring(0, index).trim(): pair.substring(index + 1).trim(),
  });
  final RpcCancellationSignal cancellation;

  /// Typed values for the procedure's context, on top of the app's
  /// bindings. Middleware attaches them, for example the authenticated user:
  ///
  /// ```dart
  /// (next) => (request) => next(request.copyWith(
  ///   bindings: request.bindings.withValue(userKey, user),
  /// ))
  /// ```
  ///
  /// Guards and handlers read them with [RpcContext.binding]. A context
  /// factory's own bindings take precedence.
  final RpcContextBindings bindings;

  /// Preserve transport metadata and observers when middleware rewrites a request.
  RpcHttpRequest copyWith({
    String? method,
    String? path,
    Map<String, String>? headers,
    Map<String, String>? queryParameters,
    Map<String, List<String>>? queryParametersAll,
    String? body,
    List<int>? bodyBytes,
    RpcContextBindings? bindings,
  }) => RpcHttpRequest._withRouting(
    (method == null || method == this.method) &&
            (path == null || path == this.path)
        ? _restRouting
        : null,
    request: this,
    method: method,
    path: path,
    headers: headers,
    queryParameters: queryParameters,
    queryParametersAll: queryParametersAll,
    body: body,
    bodyBytes: bodyBytes,
    bindings: bindings,
  );
}

sealed class RpcHttpBody {
  const RpcHttpBody();
}

final class RpcBufferedHttpBody extends RpcHttpBody {
  const RpcBufferedHttpBody(this.value);

  final Object? value;
}

final class RpcStreamingHttpBody extends RpcHttpBody {
  const RpcStreamingHttpBody(this.chunks, {this.flushEachChunk = true});

  final Stream<List<int>> chunks;

  /// Flush each chunk for low latency, or use HTTP buffering for throughput.
  final bool flushEachChunk;
}

final class RpcHttpResponse {
  const RpcHttpResponse({
    required this.statusCode,
    this.headers = const {},
    this.headerValues = const {},
    this.cookies = const [],
    Object? body,
  }) : _body = body,
       _stream = null,
       _flushEachChunk = true;

  RpcHttpResponse.streaming({
    required this.statusCode,
    this.headers = const {},
    this.headerValues = const {},
    this.cookies = const [],
    required Stream<List<int>> body,
    bool flushEachChunk = true,
  }) : _body = null,
       _stream = body,
       _flushEachChunk = flushEachChunk;

  final int statusCode;
  final Map<String, String> headers;

  /// Repeated headers such as Set-Cookie, kept separate instead of comma-joined.
  final Map<String, List<String>> headerValues;
  final List<Cookie> cookies;

  factory RpcHttpResponse.redirect(
    Uri location, {
    int statusCode = HttpStatus.found,
  }) {
    if (statusCode < 300 || statusCode > 399 || statusCode == 304)
      throw ArgumentError.value(statusCode, 'statusCode');
    return RpcHttpResponse(
      statusCode: statusCode,
      headers: {'location': location.toString()},
    );
  }

  static Future<RpcHttpResponse> download(
    File file, {
    String? filename,
    String contentType = 'application/octet-stream',
  }) async {
    final name = filename ?? file.uri.pathSegments.last;
    if (name.contains(RegExp(r'[\r\n]')))
      throw ArgumentError.value(filename, 'filename');
    final escaped = name.replaceAll('\\', '\\\\').replaceAll('"', '\\"');
    return RpcHttpResponse.streaming(
      statusCode: HttpStatus.ok,
      headers: {
        'content-type': contentType,
        'content-length': '${await file.length()}',
        'content-disposition': 'attachment; filename="$escaped"',
      },
      body: file.openRead(),
      flushEachChunk: false,
    );
  }

  final Object? _body;
  final Stream<List<int>>? _stream;
  final bool _flushEachChunk;

  RpcHttpBody get content => _stream == null
      ? RpcBufferedHttpBody(_body)
      : RpcStreamingHttpBody(_stream, flushEachChunk: _flushEachChunk);

  Object? get body => _stream ?? _body;

  bool get isStreaming => _stream != null;

  RpcHttpResponse copyWith({
    int? statusCode,
    Map<String, String>? headers,
    Map<String, List<String>>? headerValues,
    List<Cookie>? cookies,
    RpcHttpBody? content,
  }) {
    final effectiveContent = content ?? this.content;
    return switch (effectiveContent) {
      RpcBufferedHttpBody(:final value) => RpcHttpResponse(
        statusCode: statusCode ?? this.statusCode,
        headers: headers ?? this.headers,
        headerValues: headerValues ?? this.headerValues,
        cookies: cookies ?? this.cookies,
        body: value,
      ),
      RpcStreamingHttpBody(:final chunks, :final flushEachChunk) =>
        RpcHttpResponse.streaming(
          statusCode: statusCode ?? this.statusCode,
          headers: headers ?? this.headers,
          headerValues: headerValues ?? this.headerValues,
          cookies: cookies ?? this.cookies,
          body: chunks,
          flushEachChunk: flushEachChunk,
        ),
    };
  }
}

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

final class RestRouteMatch {
  const RestRouteMatch({required this.route, required this.pathParameters});

  final RegisteredRestRoute route;
  final Map<String, String> pathParameters;
}

final class _IndexedRestRoute {
  const _IndexedRestRoute({required this.route, required this.parameterSlots});

  final RegisteredRestRoute route;
  final List<({int index, String name})> parameterSlots;
  bool get hasPathParameters => parameterSlots.isNotEmpty;
}

final class _RestRouteTrieNode {
  final Map<String, _RestRouteTrieNode> literalChildren = {};
  final Map<String, _IndexedRestRoute> routesByMethod = {};
  _RestRouteTrieNode? parameterChild;

  /// Methods of the routes at or below this node, to prune lookups.
  final Set<String> methods = {};
}

final class _RestRequestPath {
  _RestRequestPath(String path) : normalized = _normalizePath(path);

  final String normalized;
  late final bool _isEncoded = normalized.contains('%');
  bool _isMalformed = false;

  /// The decoded segments. The path is split first, so an encoded `/` stays
  /// inside its segment. A segment that cannot be decoded is kept as sent.
  late final List<String> segments = _isEncoded
      ? [
          for (final segment in _splitPathSegments(normalized))
            _decodeSegment(segment) ?? _keepMalformed(segment),
        ]
      : _splitPathSegments(normalized);

  /// Whether a segment's percent escapes do not decode to UTF-8.
  bool get isMalformed {
    if (!_isEncoded) return false;
    segments;
    return _isMalformed;
  }

  /// The key for all-literal routes, or null when a segment holds a `/`,
  /// which joined would read as two segments.
  late final String? canonical =
      _isEncoded && segments.any((segment) => segment.contains('/'))
      ? null
      : _isEncoded ||
            normalized.contains('//') ||
            (normalized.length > 1 && normalized.endsWith('/'))
      ? _canonicalPathForSegments(segments)
      : normalized;

  String _keepMalformed(String segment) {
    _isMalformed = true;
    return segment;
  }
}

final class _ResolvedRestRequest {
  _ResolvedRestRequest(this.registry, RpcHttpRequest request)
    : path = _RestRequestPath(request.path) {
    match =
        registry._match(request.method, path) ??
        (request.method.toUpperCase() == 'HEAD'
            ? registry._match('GET', path)
            : null);
  }

  final RestRouteRegistry registry;
  final _RestRequestPath path;
  late final RestRouteMatch? match;
  late final List<String> allowedMethods = registry._allowedMethodsFor(path);
}

/// Matches REST requests to registered routes.
///
/// A request path is split into segments and each is percent-decoded, so
/// path parameters arrive decoded and an encoded `/` stays inside its
/// parameter. Write the literal segments of a route unencoded. A path with an
/// escape that is not UTF-8 matches nothing; serving it answers
/// `BAD_REQUEST` when a route would otherwise take it.
///
/// When several routes match a path, the more specific one wins: segments are
/// compared left to right and the first literal segment beats a `:parameter`
/// in the same position, so `/users/me` answers before `/users/:id` and
/// `/users/:id` before `/:group/list`. Registration order does not matter.
///
/// Route paths follow the [RestRouteTemplate] grammar from `dart_orpc_core`:
/// a leading `/`, whole-segment `:name` parameters with unique identifier
/// names, and unencoded literals. Construction throws a
/// [RestRouteTemplateException] naming the method and path of a route that
/// breaks it, and a [StateError] for two routes with the same method and
/// shape.
final class RestRouteRegistry {
  RestRouteRegistry(Iterable<RegisteredRestRoute> routes)
    : _routes = List<RegisteredRestRoute>.unmodifiable(routes) {
    final templates = [
      for (final route in _routes)
        RestRouteTemplate.parse(
          route.path,
          context: 'REST route ${route.method.toUpperCase()} ${route.path}',
        ),
    ];
    _ensureUniqueRoutes(_routes);

    for (var routeIndex = 0; routeIndex < _routes.length; routeIndex++) {
      final route = _routes[routeIndex];
      final method = route.method.toUpperCase();
      final segments = templates[routeIndex].segments;
      final indexedRoute = _IndexedRestRoute(
        route: route,
        parameterSlots: [
          for (var index = 0; index < segments.length; index++)
            if (segments[index] case RestParameterSegment(:final name))
              (index: index, name: name),
        ],
      );

      if (!indexedRoute.hasPathParameters) {
        final canonicalPath = _canonicalPathForSegments([
          for (final segment in segments) (segment as RestLiteralSegment).value,
        ]);
        _exactRoutes.putIfAbsent(method, () => {})[canonicalPath] =
            indexedRoute;
        _exactMethodsByPath.putIfAbsent(canonicalPath, () => {}).add(method);
        continue;
      }

      var node = _parameterizedRouteRoot;
      node.methods.add(method);
      for (final segment in segments) {
        switch (segment) {
          case RestParameterSegment():
            node = node.parameterChild ??= _RestRouteTrieNode();
          case RestLiteralSegment(:final value):
            node = node.literalChildren.putIfAbsent(
              value,
              _RestRouteTrieNode.new,
            );
        }
        node.methods.add(method);
      }
      node.routesByMethod[method] = indexedRoute;
    }
  }

  final List<RegisteredRestRoute> _routes;
  final Map<String, Map<String, _IndexedRestRoute>> _exactRoutes = {};
  final Map<String, Set<String>> _exactMethodsByPath = {};
  final _RestRouteTrieNode _parameterizedRouteRoot = _RestRouteTrieNode();

  Iterable<RegisteredRestRoute> get routes => _routes;

  /// Retains one resolution through body/header copies of this request.
  /// Rewriting method/path or using another registry invalidates the result.
  RpcHttpRequest prepareRequest(RpcHttpRequest request) {
    if (identical(request._restRouting?.registry, this)) return request;
    return RpcHttpRequest._withRouting(
      _ResolvedRestRequest(this, request),
      request: request,
    );
  }

  /// Resolves explicit HEAD routes before falling back to GET.
  RestRouteMatch? matchRequest(RpcHttpRequest request) {
    final resolution = _resolve(request);
    return resolution.path.isMalformed ? null : resolution.match;
  }

  _ResolvedRestRequest _resolve(RpcHttpRequest request) {
    final cached = request._restRouting;
    return cached != null && identical(cached.registry, this)
        ? cached
        : _ResolvedRestRequest(this, request);
  }

  RestRouteMatch? match({required String method, required String path}) {
    final requestPath = _RestRequestPath(path);
    return requestPath.isMalformed ? null : _match(method, requestPath);
  }

  RestRouteMatch? _match(String method, _RestRequestPath path) {
    final normalizedMethod = method.toUpperCase();
    // An all-literal route is more specific than any parameterized one.
    final matchedRoute =
        _exactRoutes[normalizedMethod]?[path.canonical] ??
        _findParameterizedRestRoute(
          node: _parameterizedRouteRoot,
          pathSegments: path.segments,
          pathIndex: 0,
          method: normalizedMethod,
        );

    if (matchedRoute == null) {
      return null;
    }

    final pathParameters = matchedRoute.hasPathParameters
        ? _pathParametersFor(matchedRoute.parameterSlots, path.segments)
        : const <String, String>{};
    return RestRouteMatch(
      route: matchedRoute.route,
      pathParameters: pathParameters,
    );
  }

  List<String> allowedMethodsFor(String path) {
    return _allowedMethodsFor(_RestRequestPath(path));
  }

  List<String> _allowedMethodsFor(_RestRequestPath path) {
    final methods = <String>{...?_exactMethodsByPath[path.canonical]};
    if (_parameterizedRouteRoot.methods.isNotEmpty) {
      _collectParameterizedRestMethods(
        node: _parameterizedRouteRoot,
        pathSegments: path.segments,
        pathIndex: 0,
        methods: methods,
      );
    }

    final sorted = methods.toList(growable: false)..sort();
    return sorted;
  }

  static void _ensureUniqueRoutes(List<RegisteredRestRoute> routes) {
    final seenSignatures = <String>{};

    for (final route in routes) {
      final signature =
          '${route.method.toUpperCase()} ${_normalizeRouteSignature(route.path)}';
      if (!seenSignatures.add(signature)) {
        throw StateError('Duplicate REST route "$signature".');
      }
    }
  }
}

/// Creates a handler with string JSON bodies by default. [encodeJsonToBytes]
/// opts into UTF-8 bodies for successful RPC/REST calls and OpenAPI output.
/// [RpcHttpApp] and generated `buildRpcApp()` helpers enable it by default.
/// [openApiDocument] is serialized once at construction as a startup snapshot.
/// Disabling [sseFlushEachChunk] trades immediate SSE delivery for buffering.
RpcHttpHandler createRpcHttpHandler({
  required RpcProcedureRegistry procedures,
  RestRouteRegistry? restRoutes,
  JsonObject? openApiDocument,
  String openApiPath = '/openapi.json',
  String? docsHtml,
  String docsPath = '/docs',
  RpcHttpBasicAuth? docsBasicAuth,
  RpcHttpStaticOptions? staticAssets,
  RpcHttpHealthOptions? health,
  RpcHttpMetricsOptions? metrics,
  RpcHttpMetricsCollector? metricsCollector,
  bool Function()? isReady,
  RpcContextBindings bindings = const RpcContextBindings.empty(),
  RpcContextFactory? contextFactory,
  Duration sseHeartbeatInterval = const Duration(seconds: 15),
  bool sseFlushEachChunk = true,
  bool encodeJsonToBytes = false,
  Iterable<RpcHttpMiddleware> middleware = const [],
  RpcErrorMapper? mapError,
  DtoSchemaRegistry? dtoSchemas,
}) => rpcHttpHandlerWith(
  createRpcHttpDispatch(
    procedures: procedures,
    dtoSchemas: dtoSchemas,
    restRoutes: restRoutes,
    openApiDocument: openApiDocument,
    openApiPath: openApiPath,
    docsHtml: docsHtml,
    docsPath: docsPath,
    docsBasicAuth: docsBasicAuth,
    staticAssets: staticAssets,
    health: health,
    metrics: metrics,
    metricsCollector: metricsCollector,
    isReady: isReady,
    bindings: bindings,
    contextFactory: contextFactory,
    sseHeartbeatInterval: sseHeartbeatInterval,
    sseFlushEachChunk: sseFlushEachChunk,
    encodeJsonToBytes: encodeJsonToBytes,
    mapError: mapError,
  ),
  middleware,
);

/// [dispatch] as an [RpcHttpHandler] that always returns a Future (a
/// synchronous error becomes a failed one), wrapped in [middleware].
/// Not exported.
RpcHttpHandler rpcHttpHandlerWith(
  RpcHttpDispatch dispatch,
  Iterable<RpcHttpMiddleware> middleware,
) {
  Future<RpcHttpResponse> handler(RpcHttpRequest request) {
    try {
      final response = dispatch(request);
      return response is Future<RpcHttpResponse>
          ? response
          : Future.value(response);
    } catch (error, stack) {
      return Future.error(error, stack);
    }
  }

  return _applyMiddleware(handler, middleware);
}

/// The handler [createRpcHttpHandler] builds, without middleware, answering
/// without a Future when nothing in the request waits. Not exported.
RpcHttpDispatch createRpcHttpDispatch({
  required RpcProcedureRegistry procedures,
  RestRouteRegistry? restRoutes,
  JsonObject? openApiDocument,
  String openApiPath = '/openapi.json',
  String? docsHtml,
  String docsPath = '/docs',
  RpcHttpBasicAuth? docsBasicAuth,
  RpcHttpStaticOptions? staticAssets,
  RpcHttpHealthOptions? health,
  RpcHttpMetricsOptions? metrics,
  RpcHttpMetricsCollector? metricsCollector,
  bool Function()? isReady,
  RpcContextBindings bindings = const RpcContextBindings.empty(),
  RpcContextFactory? contextFactory,
  Duration sseHeartbeatInterval = const Duration(seconds: 15),
  bool sseFlushEachChunk = true,
  bool encodeJsonToBytes = false,
  RpcErrorMapper? mapError,
  DtoSchemaRegistry? dtoSchemas,
}) {
  final effectiveRestRoutes = restRoutes ?? RestRouteRegistry(const []);
  final multipartInputs = _MultipartInputs(dtoSchemas);
  // Handlers reach other procedures with `context.invoke`.
  if (bindings.get(rpcInvokerKey) == null) {
    bindings = bindings.withValue(
      rpcInvokerKey,
      createHttpRpcInvoker(procedures, mapError: mapError),
    );
  }
  for (final route in effectiveRestRoutes.routes) {
    if (_isReservedRpcPath(route.path)) {
      throw ArgumentError.value(
        route.path,
        'restRoutes',
        'REST routes cannot use /rpc or the paths under it, which serve RPC '
            'calls',
      );
    }
  }
  final normalizedOpenApiPath = _normalizePath(openApiPath);
  final normalizedDocsPath = _normalizePath(docsPath);
  final normalizedStaticPath = staticAssets != null
      ? _normalizePath(staticAssets.path)
      : null;
  final normalizedHealthPath = health != null
      ? _normalizePath(health.path)
      : null;
  final normalizedMetricsPath = metrics != null
      ? _normalizePath(metrics.path)
      : null;
  final Object Function(Object?) encodeJson = encodeJsonToBytes
      ? _encodeJsonBytes
      : jsonEncode;
  // The generated document is a startup snapshot, shared by all requests.
  final encodedDocument = openApiDocument == null
      ? null
      : encodeJson(openApiDocument);
  final encodedOpenApiDocument = encodedDocument is List<int>
      ? Uint8List.fromList(encodedDocument).asUnmodifiableView()
      : encodedDocument;

  return (RpcHttpRequest request) {
    final path = _normalizePath(request.path);
    if (docsBasicAuth != null &&
        (path == normalizedOpenApiPath || path == normalizedDocsPath)) {
      final unauthorizedResponse = _requireDocsBasicAuth(
        request,
        docsBasicAuth,
      );
      if (unauthorizedResponse != null) {
        return unauthorizedResponse;
      }
    }

    if (normalizedHealthPath != null && path == normalizedHealthPath) {
      return _handleHealthRequest(request, options: health!);
    }
    if (health?.livenessPath != null &&
        path == _normalizePath(health!.livenessPath!)) {
      return _handleHealthRequest(request, options: health, check: () => true);
    }
    if (health?.readinessPath != null &&
        path == _normalizePath(health!.readinessPath!)) {
      return _handleHealthRequest(
        request,
        options: health,
        check: () async =>
            (isReady?.call() ?? true) &&
            await (health.readinessCheck?.call() ??
                health.check?.call() ??
                true),
      );
    }

    if (normalizedMetricsPath != null && path == normalizedMetricsPath) {
      return _handleMetricsRequest(
        request,
        options: metrics!,
        collector: metricsCollector,
      );
    }

    if (path == normalizedOpenApiPath) {
      return _handleOpenApiRequest(
        request,
        encodedDocument: encodedOpenApiDocument,
      );
    }

    if (path == normalizedDocsPath) {
      return _handleDocsRequest(request, docsHtml: docsHtml);
    }

    if (path == '/rpc' || path.startsWith(_rpcMethodPathPrefix)) {
      return _handleRpcRequest(
        request,
        path: path,
        procedures: procedures,
        multipartInputs: multipartInputs,
        bindings: bindings,
        contextFactory: contextFactory,
        encodeJson: encodeJson,
        mapError: mapError,
        sseHeartbeatInterval: sseHeartbeatInterval,
        sseFlushEachChunk: sseFlushEachChunk,
      );
    }

    final restResolution = effectiveRestRoutes._resolve(request);
    final restMatch = restResolution.match;
    if (restMatch != null) {
      if (restResolution.path.isMalformed) {
        return _rpcErrorResponse(
          RpcException.badRequest(
            'Request path has a percent escape that is not valid UTF-8.',
          ),
          request,
        );
      }
      return _handleRestRequest(
        request,
        path: path,
        match: restMatch,
        multipartInputs: multipartInputs,
        bindings: bindings,
        contextFactory: contextFactory,
        sseHeartbeatInterval: sseHeartbeatInterval,
        sseFlushEachChunk: sseFlushEachChunk,
        encodeJson: encodeJson,
        mapError: mapError,
      );
    }

    final routeMethods = restResolution.allowedMethods;
    if (routeMethods.isNotEmpty) {
      final allowHeader = _restAllowHeader(routeMethods);
      if (request.method.toUpperCase() == 'OPTIONS') {
        return RpcHttpResponse(
          statusCode: HttpStatus.noContent,
          headers: {'allow': allowHeader},
        );
      }
      return _methodNotAllowedResponse(
        'REST endpoint only accepts $allowHeader requests.',
        allow: allowHeader,
      );
    }

    if (normalizedStaticPath != null) {
      final isAtStaticPath = path == normalizedStaticPath;
      final isSubPath = normalizedStaticPath == '/'
          ? true
          : path.startsWith('$normalizedStaticPath/');

      if (isAtStaticPath || isSubPath) {
        return _handleStaticRequest(request, options: staticAssets!).then(
          (staticResponse) => staticResponse.statusCode != HttpStatus.notFound
              ? staticResponse
              : _notFoundResponse,
        );
      }
    }

    return _notFoundResponse;
  };
}

/// The answer to a path nothing serves: a `NOT_FOUND` error envelope, like
/// every other error.
final _notFoundResponse = _jsonResponse(
  HttpStatus.notFound,
  encodeRpcError(RpcException.notFound('No endpoint matches this path.')).json,
);

/// The `Allow` header of a REST path whose routes take [routeMethods]: those
/// methods, `HEAD` when `GET` is among them, and `OPTIONS`, which every REST
/// path answers (RFC 9110, section 9.3.7), sorted.
String _restAllowHeader(List<String> routeMethods) {
  final methods = {...routeMethods, 'OPTIONS'};
  if (methods.contains('GET')) methods.add('HEAD');
  return (methods.toList()..sort()).join(', ');
}

/// The answer to a known path asked with a method it does not accept: a
/// `METHOD_NOT_ALLOWED` error envelope, with the methods it does accept in
/// [allow].
RpcHttpResponse _methodNotAllowedResponse(
  String message, {
  required String allow,
}) => _jsonResponse(
  HttpStatus.methodNotAllowed,
  encodeRpcError(RpcException.methodNotAllowed(message)).json,
  extraHeaders: {'allow': allow},
);

RpcHttpHandler _applyMiddleware(
  RpcHttpHandler handler,
  Iterable<RpcHttpMiddleware> middleware,
) {
  final pipeline = middleware.toList(growable: false);
  var current = handler;
  for (final layer in pipeline.reversed) {
    current = layer(current);
  }
  return current;
}

RpcHttpResponse? _requireDocsBasicAuth(
  RpcHttpRequest request,
  RpcHttpBasicAuth basicAuth,
) {
  final authorization = lookupRestHeader(request.headers, 'authorization');
  if (authorization == null) {
    return _docsUnauthorizedResponse(basicAuth.realm);
  }

  const prefix = 'basic ';
  if (authorization.length < prefix.length ||
      authorization.substring(0, prefix.length).toLowerCase() != prefix) {
    return _docsUnauthorizedResponse(basicAuth.realm);
  }

  final encoded = authorization.substring(prefix.length).trim();
  if (encoded.isEmpty) {
    return _docsUnauthorizedResponse(basicAuth.realm);
  }

  late final String decoded;
  try {
    decoded = utf8.decode(base64Decode(encoded));
  } catch (_) {
    return _docsUnauthorizedResponse(basicAuth.realm);
  }

  final separatorIndex = decoded.indexOf(':');
  if (separatorIndex == -1) {
    return _docsUnauthorizedResponse(basicAuth.realm);
  }

  final username = decoded.substring(0, separatorIndex);
  final password = decoded.substring(separatorIndex + 1);
  if (username != basicAuth.username || password != basicAuth.password) {
    return _docsUnauthorizedResponse(basicAuth.realm);
  }

  return null;
}

RpcHttpResponse _docsUnauthorizedResponse(String realm) {
  final escapedRealm = realm.replaceAll('"', r'\"');
  return RpcHttpResponse(
    statusCode: HttpStatus.unauthorized,
    headers: {
      'content-type': 'text/plain; charset=utf-8',
      'www-authenticate': 'Basic realm="$escapedRealm"',
    },
    body: 'Unauthorized',
  );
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

/// The paths under `/rpc` that each name one procedure: `/rpc/{method}`.
const _rpcMethodPathPrefix = '/rpc/';

/// Whether [path] is `/rpc` or under it, which REST routes may not use.
bool _isReservedRpcPath(String path) {
  final normalized = _normalizePath(path);
  return normalized == '/rpc' || normalized.startsWith(_rpcMethodPathPrefix);
}

/// Answers an RPC call: `POST /rpc` with a `{method, input}` envelope, or
/// `POST /rpc/{method}` with the input itself as the body (none when the
/// body is empty). Both answer with the same envelope.
///
/// A server-stream procedure called with `accept: text/event-stream` streams
/// its events as server-sent events instead, framed like a
/// `RestMapping.sse` route: one `data:` line per event, then
/// `event: dart-orpc-complete` or `event: dart-orpc-error`. This is what
/// `HttpRpcTransport.subscribe` reads.
Future<RpcHttpResponse> _handleRpcRequest(
  RpcHttpRequest request, {
  required String path,
  required RpcProcedureRegistry procedures,
  required _MultipartInputs multipartInputs,
  required RpcContextBindings bindings,
  RpcContextFactory? contextFactory,
  required Object Function(Object?) encodeJson,
  RpcErrorMapper? mapError,
  required Duration sseHeartbeatInterval,
  required bool sseFlushEachChunk,
}) async {
  if (request.method != 'POST') {
    return _methodNotAllowedResponse(
      'RPC endpoint only accepts POST requests.',
      allow: 'POST',
    );
  }

  try {
    final contentTypeHeader = lookupRestHeader(request.headers, 'content-type');
    final multipart = isMultipartMediaType(contentTypeHeader);
    // A body needs a type: a cross-site `fetch` of an untyped Blob sends
    // none, without a CORS preflight.
    if (contentTypeHeader == null
        ? request._hasBody
        : !multipart && !isJsonMediaType(contentTypeHeader)) {
      throw const RpcException(
        code: RpcErrorCode.unsupportedMediaType,
        message:
            'RPC requests require a JSON or multipart/form-data content type.',
      );
    }
    final RpcRequest rpcRequest;
    if (path == '/rpc') {
      rpcRequest = RpcRequest.fromJson(
        multipart
            ? _decodeMultipartBody(request, contentTypeHeader!)
            : _decodeRpcJsonBody(request),
      );
    } else {
      final bytes = request.bodyBytes;
      rpcRequest = RpcRequest(
        method: _rpcMethodFromPath(path),
        input: multipart
            ? _decodeMultipartBody(request, contentTypeHeader!)
            : _isBlankJson(bytes)
            ? null
            : _decodeRpcJsonBody(request),
      );
    }
    currentRpcCallObservation()?.identify(rpcRequest.method);
    if (multipart && multipartInputs.knowsSchemas) {
      final metadata = procedures.metadataOf(rpcRequest.method);
      if (metadata != null && !multipartInputs.accepts(metadata)) {
        throw RpcException(
          code: RpcErrorCode.unsupportedMediaType,
          message:
              'RPC method "${rpcRequest.method}" takes a JSON body: '
              'multipart/form-data is accepted only for inputs with files.',
        );
      }
    }
    final built = _buildContext(
      request,
      path: path,
      bindings: bindings,
      contextFactory: contextFactory,
    );
    final context = built is Future<RpcContext> ? await built : built;

    if (_acceptsEventStream(request) &&
        procedures.kindOf(rpcRequest.method) == RpcProcedureKind.serverStream) {
      final response = RpcHttpResponse.streaming(
        statusCode: HttpStatus.ok,
        headers: const {
          'content-type': 'text/event-stream; charset=utf-8',
          'cache-control': 'no-cache',
          'connection': 'keep-alive',
          'x-accel-buffering': 'no',
        },
        body: encodeSseResponseBody(
          procedures.dispatchStream(context, rpcRequest),
          heartbeatInterval: sseHeartbeatInterval,
          cancellation: context.cancellation,
          onError: request.onError,
          mapError: mapError,
        ),
        flushEachChunk: sseFlushEachChunk,
      );
      final control = context.binding(rpcHttpResponseKey);
      return control == null || control._isUnused
          ? response
          : response.copyWith(
              headers: {...response.headers, ...control.headers},
              cookies: [...response.cookies, ...control.cookies],
            );
    }

    final data = await procedures.dispatchUnary(context, rpcRequest);
    final response = _jsonResponse(
      HttpStatus.ok,
      RpcSuccessResponse(data: data).toJson(),
      encodeJson: encodeJson,
    );
    final control = context.binding(rpcHttpResponseKey);
    // REST-specific status changes must not remove or change the RPC envelope.
    return control == null || control._isUnused
        ? response
        : response.copyWith(
            headers: {...response.headers, ...control.headers},
            cookies: [...response.cookies, ...control.cookies],
          );
  } on _InvalidRpcJsonBody {
    return _rpcErrorResponse(
      RpcException.badRequest('RPC request body must be valid JSON.'),
      request,
    );
  } on RpcException catch (error, stack) {
    request.onError?.call(error, stack);
    return _rpcErrorResponse(error, request);
  } catch (error, stack) {
    request.onError?.call(error, stack);
    return _rpcErrorResponse(
      toRpcException(error, stack, mapError: mapError),
      request,
    );
  }
}

/// Whether [request] asks for `text/event-stream`.
bool _acceptsEventStream(RpcHttpRequest request) {
  final accept = lookupRestHeader(request.headers, 'accept');
  if (accept == null) return false;
  return accept
      .split(',')
      .any(
        (type) =>
            type.split(';').first.trim().toLowerCase() == 'text/event-stream',
      );
}

/// The JSON document of a multipart body, with its files in place.
///
/// A malformed body is the client's mistake and becomes `BAD_REQUEST`,
/// whose message says what is wrong.
Object? _decodeMultipartBody(RpcHttpRequest request, String contentType) {
  try {
    return RpcMultipart.decode(contentType, request.bodyBytes);
  } on FormatException catch (error) {
    throw RpcException.badRequest(
      'Multipart request body is invalid: ${error.message}',
    );
  }
}

/// The request body as JSON. For invalid UTF-8 or JSON, reports the
/// [FormatException], which says where parsing failed, and throws
/// [_InvalidRpcJsonBody].
Object? _decodeRpcJsonBody(RpcHttpRequest request) {
  try {
    return _utf8Json.convert(request.bodyBytes);
  } on FormatException {
    // Slow path for the exact error: invalid UTF-8 or invalid JSON.
    try {
      return jsonDecode(request.body);
    } on FormatException catch (error, stack) {
      request.onError?.call(error, stack);
      throw const _InvalidRpcJsonBody();
    }
  }
}

/// An RPC body that is not JSON, already reported.
final class _InvalidRpcJsonBody implements Exception {
  const _InvalidRpcJsonBody();
}

/// The procedure `/rpc/{method}` names, percent-decoded.
String _rpcMethodFromPath(String path) {
  final encoded = path.substring(_rpcMethodPathPrefix.length);
  final String method;
  try {
    method = Uri.decodeComponent(encoded);
  } on ArgumentError {
    throw RpcException.badRequest('RPC method in the path is malformed.');
  }
  return method;
}

/// Answers a matched REST route. Without a context factory, guards or an
/// async controller method, the answer needs no Future.
FutureOr<RpcHttpResponse> _handleRestRequest(
  RpcHttpRequest request, {
  required String path,
  required RestRouteMatch match,
  required _MultipartInputs multipartInputs,
  required RpcContextBindings bindings,
  RpcContextFactory? contextFactory,
  required Duration sseHeartbeatInterval,
  required bool sseFlushEachChunk,
  required Object Function(Object?) encodeJson,
  RpcErrorMapper? mapError,
}) {
  FutureOr<RpcHttpResponse> withContext(RpcContext context) {
    final route = match.route;
    final metadata = route.metadata;
    if (metadata != null) {
      currentRpcCallObservation()?.identify(metadata.rpcMethod);
    }
    FutureOr<RpcHttpResponse> respond(RpcContext context) => _respondRest(
      route,
      context,
      request,
      match.pathParameters,
      sseHeartbeatInterval: sseHeartbeatInterval,
      sseFlushEachChunk: sseFlushEachChunk,
      encodeJson: encodeJson,
      mapError: mapError,
    );
    if (metadata != null && route.guards.isNotEmpty) {
      // The handler gets the context with what the guards bound.
      return runRpcGuards(
        route.guards,
        rpcContext: context,
        procedure: metadata,
      ).then(respond);
    }
    return respond(context);
  }

  try {
    if (_restContentTypeError(match.route, request, multipartInputs)
        case final error?) {
      throw error;
    }
    final context = _buildContext(
      request,
      path: path,
      bindings: bindings,
      contextFactory: contextFactory,
    );
    final response = context is Future<RpcContext>
        ? context.then(withContext)
        : withContext(context);
    return response is Future<RpcHttpResponse>
        ? _restFailures(response, request, mapError)
        : response;
  } catch (error, stack) {
    return _restFailure(error, stack, request, mapError);
  }
}

/// Why [route] refuses [request]'s `Content-Type`, or null when it takes
/// it, checked before guards and decoding.
///
/// A REST body route (its procedure metadata has a `body` parameter) takes
/// a JSON media type, and `multipart/form-data` only for an `@RpcInput`
/// body that [multipartInputs] accepts. A body with no `Content-Type` is
/// refused; a request with neither passes, so an optional body can be left
/// out. Routes without a body, and hand-written routes without metadata,
/// are not checked.
RpcException? _restContentTypeError(
  RegisteredRestRoute route,
  RpcHttpRequest request,
  _MultipartInputs multipartInputs,
) {
  final header = lookupRestHeader(request.headers, 'content-type');
  if (header == null && !request._hasBody) return null;
  if (isJsonMediaType(header)) return null;
  final metadata = route.metadata;
  if (metadata == null ||
      !metadata.parameters.any(
        (parameter) => parameter.source == ProcedureParameterSourceKind.body,
      )) {
    return null;
  }
  final multipartAllowed = multipartInputs.accepts(metadata);
  if (multipartAllowed && isMultipartMediaType(header)) return null;
  return RpcException(
    code: RpcErrorCode.unsupportedMediaType,
    message: multipartAllowed
        ? 'REST request bodies require an application/json or '
              'multipart/form-data content type.'
        : 'REST request bodies require an application/json content type.',
  );
}

/// Which procedures take a `multipart/form-data` body: those whose
/// `@RpcInput` holds an `RpcFile` ([DtoSchemaRegistry.holdsFiles]), the
/// inputs OpenAPI documents as multipart. Without [_schemas], as for a
/// handler built by hand, every REST `@RpcInput` body does, and RPC calls
/// are not checked.
final class _MultipartInputs {
  _MultipartInputs(this._schemas);

  final DtoSchemaRegistry? _schemas;
  final Map<String, bool> _byTypeCode = {};

  /// Whether the DTO schemas are known, so RPC calls can be checked.
  bool get knowsSchemas => _schemas != null;

  bool accepts(ProcedureMetadata metadata) {
    final typeCode = metadata.inputTypeCode;
    if (typeCode == null) return false;
    final schemas = _schemas;
    if (schemas == null) return true;
    return _byTypeCode[typeCode] ??= switch (schemas.forTypeCode(
      typeCode.endsWith('?')
          ? typeCode.substring(0, typeCode.length - 1)
          : typeCode,
    )) {
      final schema? => schemas.holdsFiles(schema),
      null => false,
    };
  }
}

/// [response], with a failure answered like [_restFailure].
Future<RpcHttpResponse> _restFailures(
  Future<RpcHttpResponse> response,
  RpcHttpRequest request,
  RpcErrorMapper? mapError,
) async {
  try {
    return await response;
  } catch (error, stack) {
    return _restFailure(error, stack, request, mapError);
  }
}

/// Reports [error] and answers it: an [RpcException] as itself, anything
/// else as what [mapError] makes of it, else a generic internal error.
RpcHttpResponse _restFailure(
  Object error,
  StackTrace stack,
  RpcHttpRequest request,
  RpcErrorMapper? mapError,
) {
  request.onError?.call(error, stack);
  return _rpcErrorResponse(
    toRpcException(error, stack, mapError: mapError),
    request,
  );
}

FutureOr<RpcHttpResponse> _respondRest(
  RegisteredRestRoute route,
  RpcContext context,
  RpcHttpRequest request,
  Map<String, String> pathParameters, {
  required Duration sseHeartbeatInterval,
  required bool sseFlushEachChunk,
  required Object Function(Object?) encodeJson,
  RpcErrorMapper? mapError,
}) {
  RpcHttpResponse controlled(RpcHttpResponse response) =>
      context.binding(rpcHttpResponseKey)?.apply(response) ?? response;

  switch (route) {
    case RestUnaryRoute():
      final response = _handleRestUnaryRoute(
        route,
        context,
        request,
        pathParameters,
        encodeJson,
      );
      return response is Future<RpcHttpResponse>
          ? response.then(controlled)
          : controlled(response);
    case RpcHttpRoute(:final handler):
      final response = handler(context, request, pathParameters);
      return response is Future<RpcHttpResponse>
          ? response.then(controlled)
          : controlled(response);
    case RestStreamRoute(:final handler):
      final metadata = route.metadata;
      return controlled(
        RpcHttpResponse.streaming(
          statusCode: metadata?.path?.statusCode ?? HttpStatus.ok,
          headers: {
            'content-type': 'text/event-stream; charset=utf-8',
            'cache-control': 'no-cache',
            'connection': 'keep-alive',
            'x-accel-buffering': 'no',
            ...?metadata?.path?.headers,
          },
          body: encodeSseResponseBody(
            handler(context, request, pathParameters),
            cursorKey: metadata?.resumeCursorKey,
            heartbeatInterval: sseHeartbeatInterval,
            cancellation: context.cancellation,
            onError: request.onError,
            mapError: mapError,
          ),
          flushEachChunk: sseFlushEachChunk,
        ),
      );
  }
}

FutureOr<RpcHttpResponse> _handleRestUnaryRoute(
  RestUnaryRoute route,
  RpcContext context,
  RpcHttpRequest request,
  Map<String, String> pathParameters,
  Object Function(Object?) encodeJson,
) {
  final output = route.handler(context, request, pathParameters);
  return output is Future<Object?>
      ? output.then((output) => _restUnaryResponse(route, output, encodeJson))
      : _restUnaryResponse(route, output, encodeJson);
}

const _jsonContentType = {'content-type': 'application/json; charset=utf-8'};

RpcHttpResponse _restUnaryResponse(
  RestUnaryRoute route,
  Object? output,
  Object Function(Object?) encodeJson,
) {
  if (output is RpcHttpResponse) return output;
  final status = route.metadata?.path?.statusCode;
  final headers = route.metadata?.path?.headers ?? const <String, String>{};
  if (route.metadata?.outputTypeCode == 'void') {
    return RpcHttpResponse(
      statusCode: status ?? HttpStatus.noContent,
      headers: headers,
    );
  }
  if (status == 204 || status == 304)
    return RpcHttpResponse(statusCode: status!, headers: headers);
  return RpcHttpResponse(
    statusCode: status ?? HttpStatus.ok,
    headers: headers.isEmpty
        ? _jsonContentType
        : {..._jsonContentType, ...headers},
    body: output is RpcJsonBytes ? output.toJsonBytes() : encodeJson(output),
  );
}

Future<RpcHttpResponse> _handleOpenApiRequest(
  RpcHttpRequest request, {
  required Object? encodedDocument,
}) async {
  if (encodedDocument == null) {
    return _notFoundResponse;
  }

  if (request.method != 'GET') {
    return _methodNotAllowedResponse(
      'OpenAPI endpoint only accepts GET requests.',
      allow: 'GET',
    );
  }

  return RpcHttpResponse(
    statusCode: HttpStatus.ok,
    headers: const {'content-type': 'application/json; charset=utf-8'},
    body: encodedDocument,
  );
}

Future<RpcHttpResponse> _handleDocsRequest(
  RpcHttpRequest request, {
  required String? docsHtml,
}) async {
  if (docsHtml == null) {
    return _notFoundResponse;
  }

  if (request.method != 'GET') {
    return _methodNotAllowedResponse(
      'Docs endpoint only accepts GET requests.',
      allow: 'GET',
    );
  }

  return RpcHttpResponse(
    statusCode: HttpStatus.ok,
    headers: const {'content-type': 'text/html; charset=utf-8'},
    body: docsHtml,
  );
}

Future<RpcHttpResponse> _handleStaticRequest(
  RpcHttpRequest request, {
  required RpcHttpStaticOptions options,
}) async {
  if (request.method != 'GET' && request.method != 'HEAD') {
    return _methodNotAllowedResponse(
      'Static assets only accept GET or HEAD requests.',
      allow: 'GET, HEAD',
    );
  }

  final normalizedPath = _normalizePath(request.path);
  final normalizedStaticPath = _normalizePath(options.path);
  var relativePath = normalizedPath.substring(normalizedStaticPath.length);
  if (relativePath.startsWith('/')) {
    relativePath = relativePath.substring(1);
  }
  if (relativePath.isEmpty) {
    relativePath = options.defaultDocument;
  }

  final baseDirectory = Directory(options.directory);
  if (!await baseDirectory.exists()) {
    return const RpcHttpResponse(statusCode: HttpStatus.notFound);
  }

  final basePath = await _resolveExistingEntityPath(baseDirectory);
  if (basePath == null) {
    return const RpcHttpResponse(statusCode: HttpStatus.notFound);
  }

  final candidatePath = File.fromUri(baseDirectory.uri.resolve(relativePath))
      .path;
  final file = File(candidatePath);
  if (!await file.exists()) {
    // If it's a directory, try index.html
    final directory = Directory(file.path);
    if (await directory.exists()) {
      final resolvedDirectoryPath = await _resolveExistingEntityPath(directory);
      if (resolvedDirectoryPath == null ||
          !_isPathWithinBase(basePath, resolvedDirectoryPath)) {
        return const RpcHttpResponse(statusCode: HttpStatus.notFound);
      }

      final indexPath = File.fromUri(
        directory.uri.resolve(options.defaultDocument),
      ).path;
      final indexFile = File(indexPath);
      if (await indexFile.exists()) {
        final resolvedIndexPath = await _resolveExistingEntityPath(indexFile);
        if (resolvedIndexPath == null ||
            !_isPathWithinBase(basePath, resolvedIndexPath)) {
          return const RpcHttpResponse(statusCode: HttpStatus.notFound);
        }

        return _serveFile(indexFile, request, options);
      }
    }

    return const RpcHttpResponse(statusCode: HttpStatus.notFound);
  }

  final resolvedFilePath = await _resolveExistingEntityPath(file);
  if (resolvedFilePath == null ||
      !_isPathWithinBase(basePath, resolvedFilePath)) {
    return const RpcHttpResponse(statusCode: HttpStatus.notFound);
  }

  return _serveFile(file, request, options);
}

Future<String?> _resolveExistingEntityPath(FileSystemEntity entity) async {
  try {
    return await entity.resolveSymbolicLinks();
  } catch (_) {
    return null;
  }
}

bool _isPathWithinBase(String basePath, String targetPath) {
  final separator = Platform.pathSeparator;
  final normalizedBase = _trimTrailingSeparator(basePath, separator: separator);
  final normalizedTarget = _trimTrailingSeparator(
    targetPath,
    separator: separator,
  );

  if (normalizedBase == normalizedTarget) {
    return true;
  }

  return normalizedTarget.startsWith('$normalizedBase$separator');
}

String _trimTrailingSeparator(String path, {required String separator}) {
  if (path.length > separator.length && path.endsWith(separator)) {
    return path.substring(0, path.length - separator.length);
  }

  return path;
}

Future<RpcHttpResponse> _serveFile(
  File file,
  RpcHttpRequest request,
  RpcHttpStaticOptions options,
) async {
  final stat = await file.stat();
  if (stat.type != FileSystemEntityType.file) {
    return const RpcHttpResponse(statusCode: HttpStatus.notFound);
  }
  final contentType = _getContentType(file.path);
  final etag =
      'W/"${stat.modified.microsecondsSinceEpoch.toRadixString(16)}-${stat.size.toRadixString(16)}"';
  final headers = {
    'content-type': contentType,
    'cache-control': options.cacheControl,
    'etag': etag,
    'last-modified': HttpDate.format(stat.modified),
    'accept-ranges': 'bytes',
  };

  if (_isFileNotModified(request, etag, stat.modified)) {
    return RpcHttpResponse(
      statusCode: HttpStatus.notModified,
      headers: headers,
    );
  }

  final range = lookupRestHeader(request.headers, 'range');
  final ifRange = lookupRestHeader(request.headers, 'if-range');
  var canRange = ifRange == null;
  if (ifRange != null &&
      !ifRange.startsWith('W/') &&
      !ifRange.startsWith('"')) {
    try {
      canRange =
          stat.modified.millisecondsSinceEpoch ~/ 1000 <=
          HttpDate.parse(ifRange).millisecondsSinceEpoch ~/ 1000;
    } on HttpException {
      canRange = false;
    }
  }
  if (request.method == 'GET' &&
      range != null &&
      canRange &&
      range.startsWith('bytes=') &&
      !range.contains(',')) {
    final match = RegExp(r'^bytes=(\d*)-(\d*)$').firstMatch(range);
    if (match != null && (match[1]!.isNotEmpty || match[2]!.isNotEmpty)) {
      final suffix = match[1]!.isEmpty;
      final first = int.tryParse(match[1]!);
      final last = int.tryParse(match[2]!);
      final start = suffix ? stat.size - (last ?? 0) : first ?? stat.size;
      final end = suffix || match[2]!.isEmpty ? stat.size - 1 : last ?? -1;
      if (stat.size == 0 ||
          (!suffix && start >= stat.size) ||
          end < 0 ||
          (!suffix && start > end) ||
          (suffix && (last ?? 0) <= 0)) {
        return RpcHttpResponse(
          statusCode: HttpStatus.requestedRangeNotSatisfiable,
          headers: {...headers, 'content-range': 'bytes */${stat.size}'},
        );
      }
      final boundedStart = start < 0 ? 0 : start;
      final boundedEnd = end >= stat.size ? stat.size - 1 : end;
      return RpcHttpResponse.streaming(
        statusCode: HttpStatus.partialContent,
        headers: {
          ...headers,
          'content-range': 'bytes $boundedStart-$boundedEnd/${stat.size}',
          'content-length': '${boundedEnd - boundedStart + 1}',
        },
        body: file.openRead(boundedStart, boundedEnd + 1),
        flushEachChunk: false,
      );
    }
  }
  headers['content-length'] = '${stat.size}';
  if (request.method == 'HEAD') {
    return RpcHttpResponse(statusCode: HttpStatus.ok, headers: headers);
  }

  return RpcHttpResponse.streaming(
    statusCode: HttpStatus.ok,
    headers: headers,
    body: file.openRead(),
    flushEachChunk: false,
  );
}

bool _isFileNotModified(
  RpcHttpRequest request,
  String etag,
  DateTime modified,
) {
  final ifNoneMatch = lookupRestHeader(request.headers, 'if-none-match');
  if (ifNoneMatch != null) {
    return ifNoneMatch.split(',').any((value) {
      final candidate = value.trim();
      return candidate == '*' ||
          candidate == etag ||
          candidate == etag.substring(2);
    });
  }

  final ifModifiedSince = lookupRestHeader(
    request.headers,
    'if-modified-since',
  );
  if (ifModifiedSince == null) {
    return false;
  }
  try {
    final since = HttpDate.parse(ifModifiedSince);
    return modified.millisecondsSinceEpoch ~/ 1000 <=
        since.millisecondsSinceEpoch ~/ 1000;
  } on HttpException {
    return false;
  }
}

String _getContentType(String path) {
  final extension = path.split('.').lastOrNull?.toLowerCase();
  switch (extension) {
    case 'html':
      return 'text/html; charset=utf-8';
    case 'js':
      return 'application/javascript; charset=utf-8';
    case 'css':
      return 'text/css; charset=utf-8';
    case 'json':
      return 'application/json; charset=utf-8';
    case 'png':
      return 'image/png';
    case 'jpg':
    case 'jpeg':
      return 'image/jpeg';
    case 'gif':
      return 'image/gif';
    case 'svg':
      return 'image/svg+xml';
    case 'ico':
      return 'image/x-icon';
    case 'txt':
      return 'text/plain; charset=utf-8';
    default:
      return 'application/octet-stream';
  }
}

Future<RpcHttpResponse> _handleHealthRequest(
  RpcHttpRequest request, {
  required RpcHttpHealthOptions options,
  FutureOr<bool> Function()? check,
}) async {
  if (request.method != 'GET') {
    return _methodNotAllowedResponse(
      'Health endpoint only accepts GET requests.',
      allow: 'GET',
    );
  }

  var isHealthy = true;
  try {
    final evaluate = check ?? options.check;
    isHealthy =
        evaluate == null ||
        await Future<bool>.sync(evaluate).timeout(options.checkTimeout);
  } catch (_) {
    isHealthy = false;
  }

  return _jsonResponse(
    isHealthy ? HttpStatus.ok : HttpStatus.serviceUnavailable,
    {
      'status': isHealthy ? 'up' : 'down',
      'timestamp': DateTime.now().toIso8601String(),
    },
  );
}

Future<RpcHttpResponse> _handleMetricsRequest(
  RpcHttpRequest request, {
  required RpcHttpMetricsOptions options,
  RpcHttpMetricsCollector? collector,
}) async {
  if (request.method != 'GET') {
    return _methodNotAllowedResponse(
      'Metrics endpoint only accepts GET requests.',
      allow: 'GET',
    );
  }

  return _jsonResponse(HttpStatus.ok, {
    'pid': pid,
    'memory_usage': ProcessInfo.currentRss,
    'uptime_seconds':
        (DateTime.now().millisecondsSinceEpoch - _startTime) ~/ 1000,
    ...?collector?.snapshot(),
  });
}

final _startTime = DateTime.now().millisecondsSinceEpoch;

/// The request's context: no Future unless [contextFactory] returns one.
FutureOr<RpcContext> _buildContext(
  RpcHttpRequest request, {
  required String path,
  required RpcContextBindings bindings,
  RpcContextFactory? contextFactory,
}) {
  final localBindings = bindings.toBuilder()
    ..addAll(request.bindings)
    ..set(rpcHttpResponseKey, RpcHttpResponseControl());
  if (request.requestId case final id?) {
    localBindings.set(rpcRequestIdKey, id);
  }
  if (contextFactory != null) {
    RpcContext complete(RpcContext context) => context.copyWith(
      bindings: (localBindings..addAll(context.bindings)).build(),
      cancellation: request.cancellation,
    );
    final context = contextFactory(request);
    return context is Future<RpcContext>
        ? context.then(complete)
        : complete(context);
  }

  return RpcContext(
    headers: request.headers,
    httpMethod: request.method,
    path: _decodedPath(path),
    bindings: localBindings.build(),
    cancellation: request.cancellation,
  );
}

/// Encodes [events] as a Server-Sent Events body.
///
/// With a [cursorKey], from `ProcedureMetadata.resumeCursorKey`, each event
/// gets an `id:` line holding its cursor, which an `EventSource` sends back
/// as `Last-Event-ID` when it reconnects.
Stream<List<int>> encodeSseResponseBody(
  Stream<Object?> events, {
  String? cursorKey,
  Duration heartbeatInterval = const Duration(seconds: 15),
  RpcCancellationSignal cancellation = RpcCancellationSignal.none,
  void Function(Object error, StackTrace stackTrace)? onError,
  RpcErrorMapper? mapError,
}) {
  late StreamController<List<int>> controller;
  StreamSubscription<Object?>? subscription;
  Timer? heartbeat;
  RpcCancellationRegistration? cancellationRegistration;
  var terminated = false;

  void addText(String value) {
    if (!controller.isClosed) {
      controller.add(utf8.encode(value));
    }
  }

  Future<void> terminateWithError(Object error, StackTrace stack) async {
    if (terminated) {
      return;
    }
    terminated = true;
    cancellationRegistration?.dispose();
    cancellationRegistration = null;
    onError?.call(error, stack);
    final rpcError = toRpcException(error, stack, mapError: mapError);
    final encoding = encodeRpcError(rpcError);
    final detailsError = encoding.detailsError;
    if (detailsError != null) {
      onError?.call(detailsError, encoding.detailsStackTrace!);
    }
    addText(
      'event: dart-orpc-error\n'
      'data: ${jsonEncode(encoding.json)}\n\n',
    );
    heartbeat?.cancel();
    await subscription?.cancel();
    await controller.close();
  }

  Future<void> complete() async {
    if (terminated) {
      return;
    }
    terminated = true;
    cancellationRegistration?.dispose();
    cancellationRegistration = null;
    addText('event: dart-orpc-complete\ndata: {}\n\n');
    heartbeat?.cancel();
    await controller.close();
  }

  Future<void> cancelFromSignal() async {
    if (terminated) {
      return;
    }
    terminated = true;
    cancellationRegistration?.dispose();
    cancellationRegistration = null;
    heartbeat?.cancel();
    await subscription?.cancel();
    if (!controller.isClosed) {
      await controller.close();
    }
  }

  controller = StreamController<List<int>>(
    onListen: () {
      cancellationRegistration = cancellation.onCancel(
        () => unawaited(cancelFromSignal()),
      );
      subscription = events.listen(
        (event) {
          if (terminated) {
            return;
          }
          try {
            final id = cursorKey == null
                ? ''
                : 'id: ${rpcStreamCursorOf(event, cursorKey)}\n';
            addText('${id}data: ${jsonEncode(event)}\n\n');
          } catch (error, stack) {
            unawaited(terminateWithError(error, stack));
          }
        },
        onError: (Object error, StackTrace stackTrace) {
          unawaited(terminateWithError(error, stackTrace));
        },
        onDone: () {
          unawaited(complete());
        },
        cancelOnError: false,
      );
      if (heartbeatInterval > Duration.zero) {
        heartbeat = Timer.periodic(heartbeatInterval, (_) {
          if (!terminated && !controller.isPaused) {
            addText(': dart-orpc-ping\n\n');
          }
        });
      }
    },
    onPause: () => subscription?.pause(),
    onResume: () => subscription?.resume(),
    onCancel: () async {
      terminated = true;
      cancellationRegistration?.dispose();
      cancellationRegistration = null;
      heartbeat?.cancel();
      await subscription?.cancel();
    },
  );

  return controller.stream;
}

/// Depth-first, literal child before parameter child, so the first route
/// found is the most specific one.
_IndexedRestRoute? _findParameterizedRestRoute({
  required _RestRouteTrieNode node,
  required List<String> pathSegments,
  required int pathIndex,
  required String method,
}) {
  if (!node.methods.contains(method)) {
    return null;
  }
  if (pathIndex == pathSegments.length) {
    return node.routesByMethod[method];
  }

  final literalChild = node.literalChildren[pathSegments[pathIndex]];
  if (literalChild != null) {
    final match = _findParameterizedRestRoute(
      node: literalChild,
      pathSegments: pathSegments,
      pathIndex: pathIndex + 1,
      method: method,
    );
    if (match != null) {
      return match;
    }
  }

  final parameterChild = node.parameterChild;
  if (parameterChild == null) {
    return null;
  }
  return _findParameterizedRestRoute(
    node: parameterChild,
    pathSegments: pathSegments,
    pathIndex: pathIndex + 1,
    method: method,
  );
}

void _collectParameterizedRestMethods({
  required _RestRouteTrieNode node,
  required List<String> pathSegments,
  required int pathIndex,
  required Set<String> methods,
}) {
  if (pathIndex == pathSegments.length) {
    methods.addAll(node.routesByMethod.keys);
    return;
  }

  final literalChild = node.literalChildren[pathSegments[pathIndex]];
  if (literalChild != null) {
    _collectParameterizedRestMethods(
      node: literalChild,
      pathSegments: pathSegments,
      pathIndex: pathIndex + 1,
      methods: methods,
    );
  }

  final parameterChild = node.parameterChild;
  if (parameterChild != null) {
    _collectParameterizedRestMethods(
      node: parameterChild,
      pathSegments: pathSegments,
      pathIndex: pathIndex + 1,
      methods: methods,
    );
  }
}

Map<String, String> _pathParametersFor(
  List<({int index, String name})> parameterSlots,
  List<String> pathSegments,
) => UnmodifiableMapView({
  for (final slot in parameterSlots) slot.name: pathSegments[slot.index],
});

String _canonicalPathForSegments(List<String> segments) {
  return segments.isEmpty ? '/' : '/${segments.join('/')}';
}

/// [segment] percent-decoded, or null when its escapes are not UTF-8.
String? _decodeSegment(String segment) {
  if (!segment.contains('%')) return segment;
  try {
    return Uri.decodeComponent(segment);
  } on FormatException {
    return null;
  } on ArgumentError {
    // An escape next to an unencoded non-ASCII character.
    return null;
  }
}

/// See [RpcHttpRequest.decodedPath].
String _decodedPath(String path) {
  if (!path.contains('%')) return path;
  return path
      .split('/')
      .map(
        (segment) =>
            _decodeSegment(segment)?.replaceAllMapped(
              _keptEncoded,
              (match) => Uri.encodeComponent(match[0]!),
            ) ??
            segment,
      )
      .join('/');
}

/// What [_decodedPath] leaves encoded: the separator, the escape character and
/// control characters, which would forge log lines.
final _keptEncoded = RegExp(r'[/%\x00-\x1f\x7f-\x9f]');

/// The non-empty segments of [path], in one fixed-length list. Counts first
/// so it allocates only the list and the segment strings, not the empty
/// pieces and iterator a `split('/').where(...)` chain makes.
List<String> _splitPathSegments(String path) {
  final length = path.length;
  var count = 0;
  var inSegment = false;
  for (var index = 0; index < length; index++) {
    if (path.codeUnitAt(index) == 0x2f) {
      inSegment = false;
    } else if (!inSegment) {
      inSegment = true;
      count++;
    }
  }
  if (count == 0) {
    return const [];
  }

  final segments = List<String>.filled(count, '');
  var next = 0;
  var start = -1;
  for (var index = 0; index <= length; index++) {
    if (index == length || path.codeUnitAt(index) == 0x2f) {
      if (start >= 0) {
        segments[next++] = path.substring(start, index);
        start = -1;
      }
    } else if (start < 0) {
      start = index;
    }
  }
  return segments;
}

String _normalizeRouteSignature(String path) {
  final normalizedPath = _normalizePath(path);
  if (normalizedPath == '/') {
    return normalizedPath;
  }

  final segments = _splitPathSegments(normalizedPath)
      .map((segment) => segment.startsWith(':') ? ':*' : segment)
      .join('/');
  return '/$segments';
}

String? lookupRestHeader(Map<String, String> headers, String name) =>
    lookupRpcHeader(headers, name);

/// The value of the query parameter [name], or `null` when it is not sent.
///
/// For a parameter that takes one value: sending it more than once is a
/// `BAD_REQUEST` with an `invalidType` issue, whose path is [inputKey], the
/// DTO JSON key the value fills, or else [name]. A list parameter reads
/// [RpcHttpRequest.queryParametersAll] instead.
String? lookupRestQueryParameter(
  RpcHttpRequest request,
  String name, {
  required String route,
  String? inputKey,
}) {
  final values = request.queryParametersAll[name];
  if (values != null && values.length > 1) {
    throw restDecodingError(
      'query parameter "$name" for "$route" must be sent only once.',
      path: [inputKey ?? name],
      code: 'invalidType',
    );
  }
  return request.queryParameters[name];
}

/// Decodes a REST JSON body with [decode].
///
/// Body failures are `BAD_REQUEST` with one issue at the root path:
/// `required` for a missing body, `invalidJson` for malformed JSON, and
/// `invalidBody` when [decode] throws something other than an
/// [RpcException]. An [RpcException] from [decode], such as one carrying
/// luthor validation issues, is rethrown unchanged.
T decodeRestBody<T>({
  required String rawBody,
  required String route,
  required String parameterName,
  required T Function(Object? rawJson) decode,
}) {
  final trimmedBody = rawBody.trim();
  if (trimmedBody.isEmpty) {
    if (null is T) {
      return null as T;
    }

    throw restDecodingError(
      'Missing required JSON body for "$route".',
      path: const [],
      code: 'required',
    );
  }

  final rawJson = _decodeRestBodyJson(trimmedBody, route: route);
  if (rawJson == null && null is T) {
    return null as T;
  }

  try {
    return decode(rawJson);
  } on RpcException {
    rethrow;
  } catch (_) {
    throw restDecodingError(
      'Failed to decode REST body parameter "$parameterName" for "$route".',
      path: const [],
      code: 'invalidBody',
    );
  }
}

/// Decodes one JSON value into the scalar [T].
///
/// Failures are `BAD_REQUEST` with one issue: `required` when the value is
/// missing, `invalidType` when its JSON type doesn't match. The issue path is
/// [issuePath], or `[name]` by default; pass `const []` when the value is the
/// whole request body.
T decodeRestJsonValue<T>({
  required Object? rawValue,
  required String source,
  required String name,
  required String route,
  List<Object>? issuePath,
}) {
  final typeName = '$T';
  final path = issuePath ?? <Object>[name];

  if (rawValue == null) {
    if (null is T) {
      return null as T;
    }

    throw restDecodingError(
      'Missing required $source "$name" for "$route".',
      path: path,
      code: 'required',
    );
  }

  if (typeName == 'String' || typeName == 'String?') {
    if (rawValue is String) {
      return rawValue as T;
    }
  } else if (typeName == 'int' || typeName == 'int?') {
    if (rawValue is int) {
      return rawValue as T;
    }
  } else if (typeName == 'double' || typeName == 'double?') {
    if (rawValue is num) {
      return rawValue.toDouble() as T;
    }
  } else if (typeName == 'bool' || typeName == 'bool?') {
    if (rawValue is bool) {
      return rawValue as T;
    }
  } else {
    throw RpcException.internalError(
      'Unsupported REST JSON value type "$typeName" for "$route".',
    );
  }

  throw restDecodingError(
    '$source "$name" for "$route" has an invalid JSON type.',
    path: path,
    code: 'invalidType',
  );
}

/// Decodes the JSON object body bound to a REST procedure's RPC input.
///
/// A blank body is an empty object. The body is decoded in one pass from its
/// bytes; malformed input falls back to the text path so errors match
/// [decodeRestBody]. The result is a fresh map that callers may extend.
JsonObject decodeRestRpcInputBody(
  RpcHttpRequest request, {
  required String route,
  required String parameterName,
}) {
  JsonObject slowPath() {
    final body = request.body;
    return body.trim().isEmpty
        ? <String, Object?>{}
        : Map<String, Object?>.from(
            decodeRestBody<JsonObject>(
              rawBody: body,
              route: route,
              parameterName: parameterName,
              decode: (rawJson) =>
                  expectJsonObject(rawJson, context: '$route body'),
            ),
          );
  }

  final contentType = lookupRestHeader(request.headers, 'content-type');
  if (isMultipartMediaType(contentType)) {
    final input = _decodeMultipartBody(request, contentType!);
    if (input is! Map<String, Object?>) {
      throw restDecodingError(
        'Body for "$route" must be a JSON object.',
        path: const [],
        code: 'invalidType',
      );
    }
    return input;
  }
  final bytes = request.bodyBytes;
  if (_isBlankJson(bytes)) return <String, Object?>{};
  final Object? rawJson;
  try {
    rawJson = _utf8Json.convert(bytes);
  } on FormatException {
    return slowPath();
  }
  if (rawJson is! Map<String, Object?>) return slowPath();
  return rawJson;
}

final _utf8Json = utf8.decoder.fuse(json.decoder);

bool _isBlankJson(List<int> bytes) {
  for (final byte in bytes) {
    if (byte != 0x20 && byte != 0x0a && byte != 0x0d && byte != 0x09) {
      return false;
    }
  }
  return true;
}

Object? _decodeRestBodyJson(String rawBody, {required String route}) {
  try {
    return jsonDecode(rawBody);
  } on FormatException {
    throw restDecodingError(
      'REST request body for "$route" must be valid JSON.',
      path: const [],
      code: 'invalidJson',
    );
  }
}

/// A REST decoding `BAD_REQUEST` carrying one validation issue whose message
/// repeats [message].
RpcHttpResponse _rpcErrorResponse(RpcException error, RpcHttpRequest request) {
  return rpcHttpErrorResponse(error, onError: request.onError);
}

/// Shared adapter error encoding; the wire code always comes from core.
///
/// Details go through [encodeRpcError]. When they cannot be encoded the
/// response keeps the real code without details, and the
/// [RpcErrorDetailsEncodingException] is passed to [onError].
RpcHttpResponse rpcHttpErrorResponse(
  RpcException error, {
  Map<String, String> headers = const {},
  void Function(Object error, StackTrace stackTrace)? onError,
}) {
  final encoding = encodeRpcError(error);
  final detailsError = encoding.detailsError;
  if (detailsError != null) {
    onError?.call(detailsError, encoding.detailsStackTrace!);
  }
  return _jsonResponse(error.statusCode, encoding.json, extraHeaders: headers);
}

// One writer per isolate, reused for every response so encoding allocates
// only the exact-size result. Encoding is synchronous, so the writer is busy
// only while a toJson or toJsonBytes call nests another encode; that nested
// call gets its own writer.
final RpcJsonWriter _scratchJsonWriter = RpcJsonWriter();
bool _scratchJsonWriterBusy = false;

Uint8List _encodeJsonBytes(Object? value) {
  if (_scratchJsonWriterBusy) {
    return (RpcJsonWriter()..writeValue(value)).takeBytes();
  }
  final writer = _scratchJsonWriter;
  _scratchJsonWriterBusy = true;
  try {
    writer.writeValue(value);
    return writer.toBytes();
  } finally {
    writer.clear();
    _scratchJsonWriterBusy = false;
  }
}

RpcHttpResponse _jsonResponse(
  int statusCode,
  Map<String, Object?> body, {
  Map<String, String> extraHeaders = const {},
  Object Function(Object?) encodeJson = jsonEncode,
}) {
  return RpcHttpResponse(
    statusCode: statusCode,
    body: encodeJson(body),
    headers: {
      'content-type': 'application/json; charset=utf-8',
      ...extraHeaders,
    },
  );
}

final class _LazyRemoteAddress {
  _LazyRemoteAddress(this._resolve);

  final String? Function() _resolve;
  late final String? value = _resolve();
}

/// Builds the request for a native HTTP exchange. [remoteAddress] runs only
/// when something reads [RpcHttpRequest.remoteAddress]. Not exported.
RpcHttpRequest nativeRpcHttpRequest({
  required String method,
  required String path,
  required Uri uri,
  required String? Function() remoteAddress,
  required Map<String, String> headers,
  required Map<String, String> queryParameters,
  required Map<String, List<String>> queryParametersAll,
  required RpcCancellationSignal cancellation,
  String? requestId,
  void Function(Object, StackTrace)? onError,
}) => RpcHttpRequest._lazyRemote(
  method: method,
  path: path,
  uri: uri,
  remoteAddress: _LazyRemoteAddress(remoteAddress),
  headers: headers,
  queryParameters: queryParameters,
  queryParametersAll: queryParametersAll,
  requestId: requestId,
  onError: onError,
  cancellation: cancellation,
);

/// The [RpcInvoker] HTTP apps bind under [rpcInvokerKey]: it calls
/// [procedures], maps errors with [mapError], and keeps each call's HTTP
/// response control to itself. Not exported.
RpcInvoker createHttpRpcInvoker(
  RpcProcedureRegistry procedures, {
  RpcErrorMapper? mapError,
}) => _HttpCallInvoker(RpcRegistryInvoker(procedures, mapError: mapError));

/// Gives each in-process call its own HTTP response control, so a called
/// procedure cannot change the headers, cookies or status of the HTTP
/// response of the call that invoked it.
final class _HttpCallInvoker implements RpcInvoker {
  const _HttpCallInvoker(this._inner);

  final RpcInvoker _inner;

  @override
  Future<Object?> invoke(RpcContext context, String method, [Object? input]) =>
      _inner.invoke(_isolated(context), method, input);

  @override
  Stream<Object?> invokeStream(
    RpcContext context,
    String method, [
    Object? input,
  ]) => _inner.invokeStream(_isolated(context), method, input);

  static RpcContext _isolated(RpcContext context) =>
      context.binding(rpcHttpResponseKey) == null
      ? context
      : context.copyWith(
          bindings: context.bindings.withValue(
            rpcHttpResponseKey,
            RpcHttpResponseControl(),
          ),
        );
}
