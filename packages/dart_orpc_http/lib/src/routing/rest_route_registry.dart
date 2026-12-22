import 'dart:collection';

import 'package:dart_orpc_core/dart_orpc_core.dart';

import '../message/rpc_http_request.dart';
import 'request_path.dart';
import 'rest_route.dart';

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
  _RestRequestPath(String path) : normalized = normalizePath(path);

  final String normalized;
  late final bool _isEncoded = normalized.contains('%');
  bool _isMalformed = false;

  /// The decoded segments. The path is split first, so an encoded `/` stays
  /// inside its segment. A segment that cannot be decoded is kept as sent.
  late final List<String> segments = _isEncoded
      ? [
          for (final segment in splitPathSegments(normalized))
            decodePathSegment(segment) ?? _keepMalformed(segment),
        ]
      : splitPathSegments(normalized);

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
      ? canonicalPathOf(segments)
      : normalized;

  String _keepMalformed(String segment) {
    _isMalformed = true;
    return segment;
  }
}

/// What [registry] found for one request. Not exported.
final class ResolvedRestRequest {
  ResolvedRestRequest(this.registry, RpcHttpRequest request)
    : _path = _RestRequestPath(request.path) {
    match =
        registry._match(request.method, _path) ??
        (request.method.toUpperCase() == 'HEAD'
            ? registry._match('GET', _path)
            : null);
  }

  final RestRouteRegistry registry;
  final _RestRequestPath _path;

  /// The route for the request; an explicit HEAD route before GET.
  late final RestRouteMatch? match;

  /// The methods of the routes at the request's path, sorted.
  late final List<String> allowedMethods = registry._allowedMethodsFor(_path);

  /// Whether the path has a percent escape that is not UTF-8.
  bool get isMalformed => _path.isMalformed;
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
        final canonicalPath = canonicalPathOf([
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
    if (_cachedResolution(request) != null) return request;
    return withRouting(request, ResolvedRestRequest(this, request));
  }

  /// Resolves explicit HEAD routes before falling back to GET.
  RestRouteMatch? matchRequest(RpcHttpRequest request) {
    final resolution = resolveRestRequest(this, request);
    return resolution.isMalformed ? null : resolution.match;
  }

  ResolvedRestRequest? _cachedResolution(RpcHttpRequest request) =>
      switch (routingOf(request)) {
        final ResolvedRestRequest cached
            when identical(cached.registry, this) =>
          cached,
        _ => null,
      };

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

/// The routing of [request], reusing what [RestRouteRegistry.prepareRequest]
/// kept with it. Not exported.
ResolvedRestRequest resolveRestRequest(
  RestRouteRegistry registry,
  RpcHttpRequest request,
) =>
    registry._cachedResolution(request) ??
    ResolvedRestRequest(registry, request);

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

String _normalizeRouteSignature(String path) {
  final normalizedPath = normalizePath(path);
  if (normalizedPath == '/') {
    return normalizedPath;
  }

  final segments = splitPathSegments(normalizedPath)
      .map((segment) => segment.startsWith(':') ? ':*' : segment)
      .join('/');
  return '/$segments';
}
