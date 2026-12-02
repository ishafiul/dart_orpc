/// The header names a request record sends as an id instead of text.
///
/// Mirrors `native/src/protocol/header_names.rs`, in the same order: the
/// index is the id. A test checks the two lists match.
abstract final class HeaderNames {
  /// Marks a known name in the name length of a header block entry.
  static const int known = 0x8000;

  /// The known names, lowercase. The index is the id.
  static const List<String> names = [
    'host',
    'connection',
    'user-agent',
    'accept',
    'accept-encoding',
    'accept-language',
    'cookie',
    'referer',
    'origin',
    'content-type',
    'content-length',
    'cache-control',
    'pragma',
    'authorization',
    'if-none-match',
    'if-modified-since',
    'if-match',
    'if-unmodified-since',
    'if-range',
    'range',
    'upgrade',
    'upgrade-insecure-requests',
    'transfer-encoding',
    'te',
    'expect',
    'dnt',
    'priority',
    'sec-ch-ua',
    'sec-ch-ua-mobile',
    'sec-ch-ua-platform',
    'sec-fetch-dest',
    'sec-fetch-mode',
    'sec-fetch-site',
    'sec-fetch-user',
    'sec-websocket-key',
    'sec-websocket-version',
    'sec-websocket-protocol',
    'sec-websocket-extensions',
    'x-forwarded-for',
    'x-forwarded-host',
    'x-forwarded-proto',
    'x-real-ip',
    'x-request-id',
    'traceparent',
    'tracestate',
    'forwarded',
  ];

  static final Map<String, int> _ids = {
    for (var id = 0; id < names.length; id++) names[id]: id,
  };

  /// The id of a lowercase [name], or -1 when it is not known.
  static int idOf(String name) => _ids[name] ?? -1;
}
