import 'dart:collection';
import 'dart:io';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:rust_http/rust_http.dart' show RustHttpServer;

import 'message/rpc_http_request.dart';
import 'middleware/cors.dart';

/// Optional policies owned by the HTTP adapter. Deadlines are disabled by default.
final class RpcHttpServerOptions {
  const RpcHttpServerOptions({
    this.cors,
    this.onError,
    this.onComplete,
    this.requestIdFactory,
    this.trustRequestId = false,
    this.maxHeaderBytes,
    this.bodyTimeout,
    this.handlerTimeout,
    this.compress = false,
    this.rateLimit,
    this.idleTimeout,
    this.maxConnections = RustHttpServer.defaultMaxConnections,
    this.minBodyBytesPerSecond = RustHttpServer.defaultMinBodyBytesPerSecond,
    this.mapError,
    this.csrf,
    this.maxRpcBatchSize,
    this.maxConcurrentStreams,
  });

  /// Applies to all responses, including failures before request middleware.
  final CorsOptions? cors;
  final void Function(RpcHttpErrorEvent event)? onError;
  final void Function(RpcHttpCompletion event)? onComplete;
  final String Function()? requestIdFactory;
  final bool trustRequestId;
  final int? maxHeaderBytes;
  final Duration? bodyTimeout;
  final Duration? handlerTimeout;
  final bool compress;
  final RpcHttpRateLimitOptions? rateLimit;

  /// How long a keep-alive connection may stay idle before the server closes
  /// it; a request head must also arrive within this time. Null keeps the
  /// server default of 30 seconds.
  ///
  /// Behind a proxy or load balancer, set it above the proxy's own idle
  /// timeout (e.g. 65 seconds for Nginx or AWS ALB), so the server never
  /// closes a connection the proxy is about to reuse.
  final Duration? idleTimeout;

  /// The most connections the server keeps open, 10000 by default. At the
  /// limit it stops accepting until one closes, and new clients wait in the
  /// OS listen queue. Null means no limit.
  final int? maxConnections;

  /// The least average rate, in bytes per second, at which a request body
  /// must arrive once the native body timeout (about two minutes, or the
  /// longest of [bodyTimeout] and `requestBodyIdleTimeout`) has passed;
  /// 240 by default. A slower body gets `408`, so a client that trickles a
  /// byte now and then cannot hold a request open. 0 turns it off.
  final int minBodyBytesPerSecond;

  /// Turns application exceptions into the [RpcException] clients get, for
  /// HTTP RPC, REST, SSE and WebSocket calls alike. Errors it returns null
  /// for become `INTERNAL_ERROR`. See [RpcErrorMapper].
  final RpcErrorMapper? mapError;

  /// The cross-site request (CSRF) check [RpcHttpApp] runs before it reads
  /// a request body. Null means the default protection: a cross-site
  /// browser request that sends `multipart/form-data` gets `403 FORBIDDEN`.
  /// [RpcHttpCsrfOptions.disabled] turns the check off. See
  /// [RpcHttpCsrfOptions].
  final RpcHttpCsrfOptions? csrf;

  /// The most calls one `POST /rpc` may batch, as a JSON array of
  /// `{method, input}` envelopes. Null, the default, refuses batches.
  ///
  /// The calls of a batch run at the same time, each with its own guards
  /// and errors. The batch is one HTTP request to everything around it:
  /// middleware, metrics, [handlerTimeout], `maxConcurrentRequests` and
  /// [rateLimit]. A client can therefore make [maxRpcBatchSize] times as many
  /// calls as [rateLimit] allows requests; keep it small, and limit
  /// sensitive procedures such as a login in a guard.
  final int? maxRpcBatchSize;

  /// The most streamed responses (server-sent events, streamed files) and
  /// upgraded connections (WebSocket) open at once; more get
  /// `503 UNAVAILABLE`. They do not count against `maxConcurrentRequests`, so
  /// idle ones cannot keep other requests out.
  ///
  /// Null, the default, means 10000 when `maxConcurrentRequests` is set, and
  /// no limit when it is not. A stream whose client left counts until its
  /// handler stops, for at most a minute.
  final int? maxConcurrentStreams;
}

/// The cross-site request forgery (CSRF) defense of [RpcHttpApp].
///
/// A browser request with an unsafe method (`POST`, `PUT`, `PATCH` or
/// `DELETE`) is cross-site when its `Sec-Fetch-Site` header is `cross-site`
/// or `same-site`; without that header, when its `Origin` is `null` or
/// names another host or port than the request's `Host`. Such a request
/// gets `403 FORBIDDEN` before its body is read, unless its `Origin` is
/// trusted. Requests with neither header, such as those from curl or a
/// Dart VM client, are not browser requests and pass.
///
/// WebSocket upgrades are checked the same way for any method and content
/// type, whatever [protectAllUnsafeMethods] says: an untrusted cross-site
/// upgrade gets `403 FORBIDDEN` before the upgrade handler runs, so a page
/// on another site cannot open a socket with the user's cookies.
///
/// An origin is trusted when [trustedOrigins] lists it, or when the CORS
/// options allow it exactly (`allowOrigin`, `allowedOrigins`) or their
/// `allowOriginPredicate` accepts it. The wildcard `allowOrigin: '*'`
/// trusts no origin.
final class RpcHttpCsrfOptions {
  /// The check, on. By default it covers `multipart/form-data` requests
  /// only, the one body type a browser can still send cross-site without a
  /// CORS preflight once JSON is required elsewhere.
  const RpcHttpCsrfOptions({
    this.protectAllUnsafeMethods = false,
    this.trustedOrigins = const [],
  }) : enabled = true;

  const RpcHttpCsrfOptions._disabled()
    : enabled = false,
      protectAllUnsafeMethods = false,
      trustedOrigins = const [];

  /// Turns the check off. The `Content-Type` rules still apply.
  static const disabled = RpcHttpCsrfOptions._disabled();

  /// Whether the check runs.
  final bool enabled;

  /// Checks every cross-site request with an unsafe method, whatever its
  /// content type, not just multipart ones. Turn it on when browsers
  /// authenticate with cookies.
  final bool protectAllUnsafeMethods;

  /// Extra trusted origins, each an exact serialized origin such as
  /// `https://app.example`: a scheme, host and optional port, with no path
  /// or trailing `/`. `*` and `null` are refused.
  final List<String> trustedOrigins;
}

/// The transport that produced an [RpcHttpErrorEvent].
enum RpcTransportKind {
  /// An HTTP exchange: RPC, REST or SSE.
  http,

  /// A call on an upgraded WebSocket connection.
  webSocket,
}

final class RpcHttpErrorEvent {
  const RpcHttpErrorEvent({
    required this.request,
    required this.error,
    required this.stackTrace,
    this.transport = RpcTransportKind.http,
    this.rpcMethod,
    this.callId,
  });

  /// The HTTP request, or the upgrade request for a WebSocket call.
  final RpcHttpRequest request;
  final Object error;
  final StackTrace stackTrace;

  /// The transport that produced the error.
  final RpcTransportKind transport;

  /// The RPC method of the failed call, when known.
  final String? rpcMethod;

  /// The transport call id of the failed call, such as a WebSocket frame id.
  final String? callId;
}

final class RpcHttpCompletion {
  const RpcHttpCompletion({
    required this.request,
    required this.route,
    required this.statusCode,
    required this.elapsed,
    required this.receivedBytes,
    required this.sentBytes,
    required this.streaming,
    required this.disconnected,
    this.failed = false,
  });
  final RpcHttpRequest request;

  /// Registered route template, or a bounded framework label for unmatched paths.
  final String route;
  final int statusCode;
  final Duration elapsed;
  final int receivedBytes;

  /// Encoded body bytes passed to the HTTP writer, excluding HTTP framing.
  final int sentBytes;
  final bool streaming;
  final bool disconnected;
  final bool failed;
}

/// Limits how many requests one client may send in a time window. Requests to
/// the health paths of `RpcHttpHealthOptions` are not counted or refused.
final class RpcHttpRateLimitOptions {
  const RpcHttpRateLimitOptions({
    required this.maxRequests,
    this.window = const Duration(minutes: 1),
    this.maxKeys = 10000,
    this.key,
  });
  final int maxRequests;
  final Duration window;

  /// Bound on the identities each limiter tracks. Identities whose window
  /// has passed are dropped first; when the table is still full, a new
  /// identity evicts the one admitted least recently, so filling the table
  /// never locks new clients out. An evicted identity starts a fresh window,
  /// as a new one would.
  final int maxKeys;

  /// The identity a request counts against. Defaults to the direct peer
  /// address, with IPv6 peers grouped by their /64 prefix: one host usually
  /// holds a whole /64, so per-address keys would let it pass as many
  /// clients. Proxy headers are never trusted implicitly.
  final String Function(RpcHttpRequest request)? key;
}

final class RpcHttpRateLimiter {
  RpcHttpRateLimiter(this.options, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now,
      _windowMicroseconds = options.window.inMicroseconds {
    if (options.maxRequests <= 0 ||
        options.window <= Duration.zero ||
        options.maxKeys <= 0) {
      throw ArgumentError('Rate limit values must be positive.');
    }
  }
  final RpcHttpRateLimitOptions options;
  final DateTime Function() _clock;
  final int _windowMicroseconds;
  final Map<String, _RateLimitBucket> _entries = {};
  int? _lastCheckMicroseconds;

  /// Null means admitted; otherwise the minimum Retry-After duration.
  Duration? check(RpcHttpRequest request) {
    final clockMicroseconds = _clock().microsecondsSinceEpoch;
    final previousCheck = _lastCheckMicroseconds;
    // Preserve timestamp and identity expiry order across wall-clock rollbacks.
    final now = previousCheck != null && clockMicroseconds < previousCheck
        ? previousCheck
        : clockMicroseconds;
    _lastCheckMicroseconds = now;
    final cutoff = now - _windowMicroseconds;
    // Admitted keys move to the end, ordering whole-bucket expiry by the latest
    // timestamp. Cleanup visits expired identities without scanning active ones.
    while (_entries.isNotEmpty &&
        _entries.values.first.requests.last <= cutoff) {
      _entries.remove(_entries.keys.first);
    }
    final key = options.key?.call(request) ?? peerRateLimitKey(request);
    final entry = _entries[key];
    if (entry == null) {
      if (_entries.length >= options.maxKeys) {
        _entries.remove(_entries.keys.first);
      }
      _entries[key] = _RateLimitBucket(now);
      return null;
    }
    while (entry.requests.isNotEmpty && entry.requests.first <= cutoff) {
      entry.requests.removeFirst();
    }
    if (entry.requests.length >= options.maxRequests) {
      return Duration(
        microseconds: entry.requests.first + _windowMicroseconds - now,
      );
    }
    entry.requests.addLast(now);
    _entries.remove(key);
    _entries[key] = entry;
    return null;
  }
}

/// The default rate limit identity of [request]: its peer address, or for
/// an IPv6 peer its /64 prefix, such as `2001:db8:0:1::/64`. An IPv4 address
/// mapped into IPv6 counts as the IPv4 address.
String peerRateLimitKey(RpcHttpRequest request) =>
    peerAddressKey(request.remoteAddress);

/// The identity [peerRateLimitKey] gives a peer at [address].
String peerAddressKey(String? address) {
  if (address == null) return 'unknown';
  if (!address.contains(':')) return address;
  final parsed = InternetAddress.tryParse(address);
  if (parsed == null || parsed.type != InternetAddressType.IPv6) {
    return address;
  }
  final bytes = parsed.rawAddress;
  final mapped =
      bytes.take(10).every((byte) => byte == 0) &&
      bytes[10] == 0xff &&
      bytes[11] == 0xff;
  if (mapped) return bytes.skip(12).join('.');
  final groups = [
    for (var index = 0; index < 8; index += 2)
      ((bytes[index] << 8) | bytes[index + 1]).toRadixString(16),
  ];
  return '${groups.join(':')}::/64';
}

final class _RateLimitBucket {
  _RateLimitBucket(int timestamp) {
    requests.addLast(timestamp);
  }

  final ListQueue<int> requests = ListQueue<int>();
}

/// The certificate and key for serving HTTPS, as PEM, for
/// [RpcHttpApp.listen] and [RpcHttpIsolateServer.start].
///
/// [certificateChain] holds the server's certificate first, then any
/// intermediates; [privateKey] is its key (PKCS#8, PKCS#1 or SEC1). TLS 1.2
/// and 1.3 are served natively, as is HTTP.
final class RpcHttpTls {
  const RpcHttpTls({required this.certificateChain, required this.privateKey});

  /// TLS with the PEM files at [certificateChain] and [privateKey], such as
  /// `fullchain.pem` and `privkey.pem` from Let's Encrypt.
  static Future<RpcHttpTls> fromFiles({
    required String certificateChain,
    required String privateKey,
  }) async => RpcHttpTls(
    certificateChain: await File(certificateChain).readAsBytes(),
    privateKey: await File(privateKey).readAsBytes(),
  );

  /// The PEM certificate chain, leaf first.
  final List<int> certificateChain;

  /// The PEM private key.
  final List<int> privateKey;
}
