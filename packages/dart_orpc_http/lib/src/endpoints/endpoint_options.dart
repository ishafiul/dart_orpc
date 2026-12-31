import 'dart:async';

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
    this.serveDotfiles = false,
  });

  final String path;
  final String directory;
  final String defaultDocument;

  /// Browser cache policy. Validators are checked on every request.
  final String cacheControl;

  /// Whether files and directories whose name starts with a dot are served.
  /// They tend to be private, such as `.env` or `.git`, so by default they
  /// are not found. `.well-known` is always served.
  final bool serveDotfiles;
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

/// Serves process and request metrics at [path].
///
/// A request whose `Accept` header names `text/plain` or
/// `application/openmetrics-text`, as Prometheus sends, gets the Prometheus
/// text format. Every other one gets JSON.
final class RpcHttpMetricsOptions {
  const RpcHttpMetricsOptions({this.path = '/metrics', this.basicAuth});

  final String path;

  /// The credentials a client must send. `null` answers everyone.
  final RpcHttpBasicAuth? basicAuth;
}
