import 'rpc_context.dart';

/// The peer of a call, bound by the HTTP and WebSocket transports.
///
/// Behind a proxy the peer is the proxy. A middleware that trusts it can bind
/// the client's address instead, from the header the proxy sets.
const rpcPeerKey = RpcContextKey<RpcPeer>('dart_orpc.peer');

/// The other end of the connection a call came over.
final class RpcPeer {
  RpcPeer(String address) : this.lazy(() => address);

  /// A peer whose address [read] finds out on first use.
  RpcPeer.lazy(String? Function() read) : _read = read;

  final String? Function() _read;

  late final String? address = _read();
}

extension RpcContextPeer on RpcContext {
  /// The address of the call's [RpcPeer], or null when the transport has
  /// none, as in-process calls and tests.
  String? get peerAddress => binding(rpcPeerKey)?.address;
}

/// The identity to count a peer at [address] by: the address, or for an IPv6
/// peer its /64 prefix, such as `2001:db8:0:1::/64`, since one host usually
/// holds a whole /64. An IPv4 address mapped into IPv6 counts as the IPv4
/// address, and null as `unknown`.
String peerAddressKey(String? address) {
  if (address == null) return 'unknown';
  if (!address.contains(':')) return address;
  final List<int> bytes;
  try {
    bytes = Uri.parseIPv6Address(address.split('%').first);
  } on FormatException {
    return address;
  }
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
