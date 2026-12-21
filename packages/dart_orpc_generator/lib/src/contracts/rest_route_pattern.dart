/// Reads the ordered parameter names of a normalized REST path, throwing for
/// a path that breaks the route template grammar.
typedef RestRouteParameterReader = List<String> Function(String path);

/// A parsed REST path shared by binding analysis and contract validation.
///
/// Parsing keeps the leading-slash normalization of `RestMapping.path`, then
/// takes parameter names from [RestRouteParameterReader]. The generator passes
/// the `RestRouteTemplate` parser from `dart_orpc_core` (see
/// `parseRestRoutePattern`), so this model stays standalone while the grammar
/// is defined once. [path] keeps its spelling, including trailing slashes.
/// [collisionPath] is the route's shape, as the router matches it: empty
/// segments are dropped and parameter names erased.
final class RestRoutePattern {
  RestRoutePattern._({
    required this.path,
    required this.collisionPath,
    required Iterable<String> parameterNames,
  }) : parameterNames = List.unmodifiable(parameterNames);

  factory RestRoutePattern.parse(
    String rawPath, {
    required RestRouteParameterReader readParameterNames,
  }) {
    final path = rawPath.isEmpty
        ? '/'
        : rawPath.startsWith('/')
        ? rawPath
        : '/$rawPath';
    final parameterNames = readParameterNames(path);
    final collisionPath =
        '/${path.split('/').where((segment) => segment.isNotEmpty).map((segment) => segment.startsWith(':') ? ':' : segment).join('/')}';
    return RestRoutePattern._(
      path: path,
      collisionPath: collisionPath,
      parameterNames: parameterNames,
    );
  }

  final String path;
  final String collisionPath;

  /// The parameter names of [path] in route order.
  final List<String> parameterNames;

  String signature(String method) => '${method.toUpperCase()} $collisionPath';
}
