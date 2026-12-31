import 'dart:io';
import 'dart:math';

import '../rpc_http_options.dart';

/// Gives each request its ID: a trusted incoming one, the app's own from
/// [RpcHttpServerOptions.requestIdFactory], or a generated one.
final class RequestIds {
  RequestIds(this._options);

  final RpcHttpServerOptions _options;

  /// Request IDs are this random per-app prefix plus a counter: unique within
  /// the app and cheap to make, unlike four secure random draws per request.
  late final String _prefix = () {
    final random = Random.secure();
    return [
      for (var i = 0; i < 2; i++)
        random.nextInt(0x100000000).toRadixString(16).padLeft(8, '0'),
    ].join();
  }();
  var _counter = 0;
  static final _valid = RegExp(r'^[A-Za-z0-9._-]{1,128}$');

  String idFor(HttpRequest request) {
    final incoming = _options.trustRequestId
        ? request.headers['x-request-id']?.singleOrNull
        : null;
    if (incoming != null && _valid.hasMatch(incoming)) return incoming;
    final factory = _options.requestIdFactory;
    if (factory == null) {
      _counter = (_counter + 1) & 0xffffffffffff;
      return '$_prefix${_counter.toRadixString(16).padLeft(16, '0')}';
    }
    final created = factory();
    if (!_valid.hasMatch(created)) {
      throw StateError('requestIdFactory returned an invalid request ID.');
    }
    return created;
  }
}
