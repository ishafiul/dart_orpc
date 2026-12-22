import '../message/rpc_http_request.dart';
import '../routing/rest_route_registry.dart';

/// Names the route of a request for metrics and logs. Labels are templates
/// or fixed paths, never what the client sent, so their number is bounded.
final class RouteLabels {
  /// [knownPaths] are the paths of the operational endpoints in use.
  RouteLabels(this._restRoutes, {required Iterable<String> knownPaths})
    : _knownPaths = List.unmodifiable(knownPaths);

  final RestRouteRegistry _restRoutes;
  final List<String> _knownPaths;

  String labelOf(RpcHttpRequest request) {
    final path = request.path;
    final route = _restRoutes.matchRequest(request)?.route;
    if (route != null) return route.path;
    if (path == '/rpc') return '/rpc';
    // One label for every procedure keeps metric cardinality bounded. Only
    // POST: a GET under /rpc is a WebSocket upgrade or a refused call.
    if (path.startsWith('/rpc/') && request.method == 'POST') {
      return '/rpc/:method';
    }
    for (final known in _knownPaths) {
      if (path == known) return known;
    }
    return '/unmatched';
  }
}
