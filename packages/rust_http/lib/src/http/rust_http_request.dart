import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import '../protocol/inbound_record.dart';
import '../websocket/websocket_host.dart';
import 'answer_channel.dart';
import 'headers/request_headers.dart';
import 'receive_buffer.dart';
import 'request_cookie.dart';
import 'response/rust_http_response.dart';

/// [HttpRequest] of the Rust-backed server.
///
/// Buffered bodies arrive in one event. With streamed bodies, the stream
/// reports chunks and native read errors as they arrive.
final class RustHttpRequest extends Stream<Uint8List>
    implements HttpRequest, ResponseRequest {
  /// A request decoded from [record].
  RustHttpRequest(this._channel, this.webSocketHost, RequestRecord record)
    : id = record.id,
      method = record.method,
      _target = record.target,
      _rawHeaders = record.rawHeaders,
      _body = record.body,
      _remoteIp = record.remoteIp,
      _remotePort = record.remotePort,
      _http10 = record.http10,
      _http2 = record.http2,
      isWebSocketUpgrade = record.isWebSocketUpgrade {
    if (record.streamingBody) _bodyStream = _newBodyStream();
  }

  final AnswerChannel _channel;

  /// The server, for a WebSocket upgrade.
  final WebSocketHost webSocketHost;

  /// The id of the request in the engine.
  final int id;

  @override
  final String method;

  final String _target;
  Uint8List _rawHeaders;
  Uint8List _body;

  /// The body, when it is streamed.
  ReceiveBuffer<Uint8List>? _bodyStream;
  bool _answered = false;
  Uint8List _remoteIp;
  final int _remotePort;
  final bool _http10;
  final bool _http2;

  /// Whether Rust found a valid WebSocket upgrade request.
  final bool isWebSocketUpgrade;

  RequestHeaders? _headers;
  // The handler closes the response; the request only creates it.
  // ignore: close_sinks
  RustHttpResponse? _response;

  static final Uint8List _empty = Uint8List(0);

  @override
  RequestHeaders get headers =>
      _headers ??= RequestHeaders(_rawHeaders, http10: _http10);

  /// Body bytes from the initial record. Streamed bytes arrive via [listen].
  Uint8List get body => _body;

  @override
  late final Uri uri = _parseTarget(_target);

  @override
  RustHttpResponse get response =>
      _response ??= RustHttpResponse(_channel, this, requestId: id);

  @override
  bool get isHead => method == 'HEAD';

  @override
  String? get acceptEncoding => headers.value(HttpHeaders.acceptEncodingHeader);

  /// Whether the response was sent or upgraded.
  bool get isAnswered => _response?.isClosed ?? false;

  /// The client closed its side before the answer; see
  /// [RustHttpResponse.clientLeft].
  void clientLeft() => response.clientLeft();

  @override
  int get contentLength => headers.chunkedTransferEncoding
      ? -1
      : _bodyStream == null
      ? _body.length
      : headers.contentLength;

  /// Queues a chunk without retaining the batch: a view into it is
  /// copied, and [isExternal] bytes, which own their memory, are not.
  void addBodyChunk(Uint8List bytes, {bool isExternal = false}) {
    _bodyStream?.add(isExternal ? bytes : Uint8List.fromList(bytes));
    _dropUnreadBody();
  }

  /// The answer is complete. A body nobody reads must then not hold up the
  /// connection.
  void answered() {
    _answered = true;
    _dropUnreadBody();
  }

  /// Drops the body once the request is answered and more of it came than
  /// fits. Reading it later fails.
  void _dropUnreadBody() {
    final stream = _bodyStream;
    if (!_answered || stream == null || stream.hasListener || !stream.isFull) {
      return;
    }
    _bodyStream = _newBodyStream()
      ..addError(
        const HttpException(
          'The request body was dropped: the response was sent before it '
          'was read.',
        ),
      )
      ..close();
    stream.drop();
  }

  ReceiveBuffer<Uint8List> _newBodyStream() => ReceiveBuffer(
    sizeOf: (bytes) => bytes.length,
    onHold: (held) => _channel.holdRequestBody(id, held: held),
  );

  /// Ends the input, optionally with a native HTTP read error.
  void endBody(int status) {
    final stream = _bodyStream;
    if (stream == null || stream.isClosed) return;
    if (status != 0) stream.addError(RustHttpBodyException(status));
    stream.close();
  }

  @override
  Uri get requestedUri {
    final host = headers.value(HttpHeaders.hostHeader) ?? '127.0.0.1';
    final scheme = _channel.isSecure ? 'https' : 'http';
    return Uri.parse('$scheme://$host$_target');
  }

  @override
  late final List<Cookie> cookies = _parseCookies();

  @override
  bool get persistentConnection => headers.persistentConnection;

  @override
  String get protocolVersion => _http2
      ? '2'
      : _http10
      ? '1.0'
      : '1.1';

  @override
  X509Certificate? get certificate => null;

  @override
  HttpSession get session =>
      throw UnsupportedError('rust_http has no HttpSession');

  /// Like dart:io, a Unix domain socket peer is `InternetAddress('')` of
  /// type unix, with port 0.
  @override
  late final HttpConnectionInfo connectionInfo = _channel.isUnixSocket
      ? _ConnectionInfo(
          InternetAddress('', type: InternetAddressType.unix),
          0,
          0,
        )
      : _ConnectionInfo(
          _remoteAddress(_remoteIp),
          _remotePort,
          _channel.localPort,
        );

  /// Stops viewing [batch]: copies the bytes this request holds from it, so
  /// a request that outlives its batch does not keep the whole batch alive.
  /// Bytes from elsewhere (a body in native memory) stay as they are.
  void detach(List<int> batch) {
    final buffer = batch is Uint8List ? batch.buffer : null;
    final headers = _headers;
    if (headers != null) {
      headers.detach();
      _rawHeaders = _empty;
    } else if (_rawHeaders.buffer == buffer) {
      _rawHeaders = Uint8List.fromList(_rawHeaders);
    }
    if (_body.buffer == buffer) _body = Uint8List.fromList(_body);
    if (_remoteIp.buffer == buffer) _remoteIp = Uint8List.fromList(_remoteIp);
  }

  @override
  StreamSubscription<Uint8List> listen(
    void Function(Uint8List event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    final stream =
        _bodyStream?.stream ??
        (_body.isEmpty
            ? const Stream<Uint8List>.empty()
            : Stream<Uint8List>.value(_body));
    return stream.listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  /// The peer address. Rust reports IPv4 peers as IPv4-mapped IPv6;
  /// dart:io reports them as plain IPv4, so they are unmapped here.
  ///
  /// The last address is kept: requests mostly come from the same few
  /// peers (a proxy, a load balancer), and `fromRawAddress` formats the
  /// address text in native code each time.
  static InternetAddress _remoteAddress(Uint8List ip) {
    final last = _lastIp;
    if (last != null && _sameBytes(last, ip)) return _lastAddress!;
    var mapped = ip.length == 16 && ip[10] == 0xff && ip[11] == 0xff;
    for (var i = 0; mapped && i < 10; i++) {
      mapped = ip[i] == 0;
    }
    final address = InternetAddress.fromRawAddress(
      mapped ? Uint8List.sublistView(ip, 12) : ip,
    );
    _lastIp = Uint8List.fromList(ip);
    _lastAddress = address;
    return address;
  }

  static Uint8List? _lastIp;
  static InternetAddress? _lastAddress;

  static bool _sameBytes(Uint8List a, Uint8List b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// A plain path skips the full parse; the result is the same.
  ///
  /// Recent targets are kept: a [Uri] cannot change, and an app gets the
  /// same few paths over and over, so most requests reuse one. The cache
  /// is emptied when full, so a scan of many paths cannot grow it.
  static Uri _parseTarget(String target) {
    final known = _uris[target];
    if (known != null) return known;
    final plain =
        target.startsWith('/') &&
        !target.startsWith('//') &&
        !target.contains('?') &&
        !target.contains('#');
    final uri = plain
        ? Uri(path: target)
        : target.startsWith('//')
        ? _parsePathTarget(target)
        : Uri.parse(target);
    if (target.length <= _maxCachedTarget) {
      if (_uris.length >= _maxCachedUris) _uris.clear();
      _uris[target] = uri;
    }
    return uri;
  }

  /// A target that starts with `/` is a path. [Uri.parse] would take what
  /// follows `//` for a host and drop it from the path.
  static Uri _parsePathTarget(String target) {
    final fragment = target.indexOf('#');
    final end = fragment < 0 ? target.length : fragment;
    final query = target.indexOf('?');
    return query < 0 || query > end
        ? Uri(path: target.substring(0, end))
        : Uri(
            path: target.substring(0, query),
            query: target.substring(query + 1, end),
          );
  }

  static const int _maxCachedUris = 256;
  static const int _maxCachedTarget = 256;
  static final Map<String, Uri> _uris = {};

  /// Each `name=value` pair of the Cookie headers, trimmed, as a [Cookie].
  /// A pair with invalid characters is skipped, like dart:io does.
  ///
  /// One pass over each header by index: no split, and a pair is checked
  /// before any string is made for it. Checking first also spares the
  /// FormatException `Cookie` throws, which costs more than the request.
  /// Checked pairs become [RequestCookie]s, which skip the second check
  /// `Cookie` would make and cut the value only when it is read.
  List<Cookie> _parseCookies() {
    final out = <Cookie>[];
    for (final header
        in headers[HttpHeaders.cookieHeader] ?? const <String>[]) {
      var start = 0;
      while (start <= header.length) {
        var end = header.indexOf(';', start);
        if (end < 0) end = header.length;
        final equals = header.indexOf('=', start);
        if (equals > start && equals < end) {
          var nameStart = start;
          var nameEnd = equals;
          while (nameStart < nameEnd && _isTrimmed(header, nameStart)) {
            nameStart++;
          }
          while (nameEnd > nameStart && _isTrimmed(header, nameEnd - 1)) {
            nameEnd--;
          }
          var valueStart = equals + 1;
          var valueEnd = end;
          while (valueStart < valueEnd && _isTrimmed(header, valueStart)) {
            valueStart++;
          }
          while (valueEnd > valueStart && _isTrimmed(header, valueEnd - 1)) {
            valueEnd--;
          }
          if (_isCookieName(header, nameStart, nameEnd) &&
              _isCookieValue(header, valueStart, valueEnd)) {
            out.add(
              RequestCookie(
                header.substring(nameStart, nameEnd),
                header,
                valueStart,
                valueEnd,
              ),
            );
          }
        }
        start = end + 1;
      }
    }
    return out;
  }

  /// Whether `String.trim` removes the code unit at [at] of [text].
  static bool _isTrimmed(String text, int at) {
    final c = text.codeUnitAt(at);
    if (c <= 0x20) return c == 0x20 || (c >= 0x09 && c <= 0x0d);
    if (c < 0x85) return false;
    return c == 0x85 ||
        c == 0xa0 ||
        c == 0x1680 ||
        (c >= 0x2000 && c <= 0x200a) ||
        c == 0x2028 ||
        c == 0x2029 ||
        c == 0x202f ||
        c == 0x205f ||
        c == 0x3000 ||
        c == 0xfeff;
  }

  /// Whether `Cookie` accepts `text[start..end]` as a name: a token, as
  /// dart:io checks it.
  static bool _isCookieName(String text, int start, int end) {
    for (var i = start; i < end; i++) {
      final c = text.codeUnitAt(i);
      if (c >= 0x80 || _cookieChars[c] & _nameChar == 0) return false;
    }
    return true;
  }

  /// Whether `Cookie` accepts `text[start..end]` as a value: RFC 6265
  /// cookie octets, optionally in double quotes, as dart:io checks it.
  static bool _isCookieValue(String text, int start, int end) {
    if (end - start >= 2 &&
        text.codeUnitAt(start) == 0x22 &&
        text.codeUnitAt(end - 1) == 0x22) {
      start++;
      end--;
    }
    for (var i = start; i < end; i++) {
      final c = text.codeUnitAt(i);
      if (c >= 0x80 || _cookieChars[c] & _valueChar == 0) return false;
    }
    return true;
  }

  static const int _nameChar = 1;
  static const int _valueChar = 2;

  /// For each ASCII code unit, whether `Cookie` accepts it in a name
  /// ([_nameChar]: visible ASCII except the separators) and in a value
  /// ([_valueChar]: visible ASCII except `"`, `,`, `;` and `\`).
  static final Uint8List _cookieChars = () {
    final chars = Uint8List(0x80);
    const separators = r'()<>@,;:\"/[]?={}';
    for (var c = 0x21; c < 0x7f; c++) {
      if (!separators.codeUnits.contains(c)) chars[c] |= _nameChar;
      if (c != 0x22 && c != 0x2c && c != 0x3b && c != 0x5c) {
        chars[c] |= _valueChar;
      }
    }
    return chars;
  }();
}

/// A native HTTP error while reading a streamed request body.
final class RustHttpBodyException implements IOException {
  /// Creates a body read error with the HTTP status for the failure.
  const RustHttpBodyException(this.statusCode);

  /// The HTTP status for the failure.
  final int statusCode;

  @override
  String toString() => 'Could not read HTTP request body (HTTP $statusCode).';
}

final class _ConnectionInfo implements HttpConnectionInfo {
  _ConnectionInfo(this.remoteAddress, this.remotePort, this.localPort);

  @override
  final InternetAddress remoteAddress;

  @override
  final int remotePort;

  @override
  final int localPort;
}
