import '../media_type.dart';
import '../message/rpc_http_request.dart';
import '../rpc_http_options.dart';
import 'cors_policy.dart';

/// The CSRF check of [RpcHttpCsrfOptions], compiled once per app.
///
/// [rejects] is ordered so that a request without browser headers costs one
/// method compare and two header lookups.
final class CompiledCsrfPolicy {
  CompiledCsrfPolicy(RpcHttpCsrfOptions options, {CompiledCorsPolicy? cors})
    : _protectAllUnsafeMethods = options.protectAllUnsafeMethods,
      _trustedOrigins = Set.unmodifiable(_validated(options.trustedOrigins)),
      _cors = cors;

  final bool _protectAllUnsafeMethods;
  final Set<String> _trustedOrigins;
  final CompiledCorsPolicy? _cors;

  static Iterable<String> _validated(List<String> origins) {
    for (final origin in origins) {
      if (origin.isEmpty ||
          origin == '*' ||
          origin == 'null' ||
          origin.endsWith('/')) {
        throw ArgumentError.value(
          origin,
          'trustedOrigins',
          'Must be an exact origin, such as https://app.example, '
              'without a trailing "/"',
        );
      }
    }
    return origins;
  }

  /// Whether [request] is a cross-site browser request this policy refuses.
  bool rejects(RpcHttpRequest request) {
    final method = request.method;
    if (method != 'POST' &&
        method != 'PUT' &&
        method != 'PATCH' &&
        method != 'DELETE') {
      return false;
    }
    final headers = request.headers;
    final site = lookupRestHeader(headers, 'sec-fetch-site');
    final origin = lookupRestHeader(headers, 'origin');
    if (site == null && origin == null) return false;
    if (!_protectAllUnsafeMethods &&
        !isMultipartMediaType(lookupRestHeader(headers, 'content-type'))) {
      return false;
    }
    return _isUntrustedCrossSite(headers, site, origin);
  }

  /// Whether the WebSocket upgrade [request] comes from a page on another
  /// site, which would get a socket carrying the user's cookies
  /// (cross-site WebSocket hijacking).
  ///
  /// Browsers send `Origin` on every WebSocket handshake, so an upgrade
  /// without one is not from a browser and passes. Otherwise the same rules
  /// as [rejects] decide, for any method and content type.
  bool rejectsUpgrade(RpcHttpRequest request) {
    final headers = request.headers;
    final origin = lookupRestHeader(headers, 'origin');
    if (origin == null) return false;
    return _isUntrustedCrossSite(
      headers,
      lookupRestHeader(headers, 'sec-fetch-site'),
      origin,
    );
  }

  bool _isUntrustedCrossSite(
    Map<String, String> headers,
    String? site,
    String? origin,
  ) {
    final crossSite = site != null
        ? _isCrossSiteValue(site)
        : origin == 'null' ||
              !_sameHostAndPort(origin!, lookupRestHeader(headers, 'host'));
    return crossSite && !_trusted(origin);
  }

  static bool _isCrossSiteValue(String site) =>
      equalsTokenIgnoringCase(site, 'cross-site') ||
      equalsTokenIgnoringCase(site, 'same-site');

  /// Whether [origin] names the host and port of [host], the `Host` header.
  /// A `Host` without a port stands for the default port of the origin's
  /// scheme.
  static bool _sameHostAndPort(String origin, String? host) {
    final originUri = Uri.tryParse(origin);
    if (originUri == null ||
        (originUri.scheme != 'http' && originUri.scheme != 'https') ||
        originUri.host.isEmpty) {
      return false;
    }
    if (host == null || host.isEmpty) return false;
    for (final unit in const ['/', '@', '?', '#', r'\']) {
      if (host.contains(unit)) return false;
    }
    final hostUri = Uri.tryParse('${originUri.scheme}://$host');
    if (hostUri == null || hostUri.host.isEmpty) return false;
    return originUri.host.toLowerCase() == hostUri.host.toLowerCase() &&
        originUri.port == hostUri.port;
  }

  bool _trusted(String? origin) {
    if (origin == null || origin == 'null') return false;
    return _trustedOrigins.contains(origin) ||
        _cors?.trustsOrigin(origin) == true;
  }
}
