import 'dart:io';

import '../rpc_observer.dart';

/// Where clients reach a server bound to [address] and [port], for
/// observers. [descriptors] are the upgrade handlers that describe their
/// endpoint, and [paths] the other HTTP endpoints in use, by name.
///
/// On a Unix domain socket, [RpcObservedServer.host] is the socket path,
/// a first `socket` endpoint is its `unix:` URI, and the other URLs are
/// what a client asks for through it (`http://localhost/rpc`). A URL host
/// cannot hold the path: hosts are case-insensitive.
RpcObservedServer describeServer(
  InternetAddress address,
  int port, {
  required bool secure,
  required Iterable<RpcHttpEndpointDescriptor> descriptors,
  required Map<String, String> paths,
}) {
  final unix = address.type == InternetAddressType.unix;
  final host = unix || address.isLoopback || !_isAnyAddress(address)
      ? address.address
      : InternetAddress.loopbackIPv4.address;
  Uri url(String plainScheme, String path) {
    final scheme = !secure
        ? plainScheme
        : switch (plainScheme) {
            'http' => 'https',
            'ws' => 'wss',
            _ => plainScheme,
          };
    return unix
        ? Uri(scheme: scheme, host: 'localhost', path: path)
        : Uri(scheme: scheme, host: host, port: port, path: path);
  }

  return RpcObservedServer(
    host: host,
    port: port,
    endpoints: [
      if (unix)
        RpcObservedEndpoint(
          name: 'socket',
          url: Uri(scheme: 'unix', path: host),
        ),
      RpcObservedEndpoint(name: 'rpc', url: url('http', '/rpc')),
      for (final described in descriptors)
        RpcObservedEndpoint(
          name: described.endpointName,
          url: url(described.endpointScheme, described.endpointPath),
        ),
      for (final MapEntry(key: name, value: path) in paths.entries)
        RpcObservedEndpoint(name: name, url: url('http', path)),
    ],
  );
}

bool _isAnyAddress(InternetAddress address) =>
    address.address == InternetAddress.anyIPv4.address ||
    address.address == InternetAddress.anyIPv6.address;
