import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import '../ffi/bindings.dart';
import '../ffi/native_library.dart';
import '../http/rust_http_tls.dart';
import '../protocol/inbound_record.dart';
import '../protocol/record_buffer.dart';
import 'http_engine.dart';
import 'native_record_buffer.dart';

/// The [HttpEngine] backed by the Rust library through `dart:ffi`.
final class FfiHttpEngine implements HttpEngine {
  /// Creates the engine. The native library must be available.
  const FfiHttpEngine();

  /// Initial size of the buffer for answers.
  static const int outboundCapacity = 1 << 16;

  @override
  ExternalBodyResolver get externalBodies => const _FinalizedBodies();

  @override
  RecordBuffer newOutboundBuffer() => NativeRecordBuffer(outboundCapacity);

  @override
  EngineServer bind(BindConfig config, int sendPort) {
    nativeLibrary.ensureAvailable();
    final flags =
        (config.shared ? 1 : 0) | (config.streamRequestBodies ? 2 : 0);
    if (config.address case final address?
        when address.type == InternetAddressType.unix) {
      return _bindUnix(address, config, sendPort, flags);
    }
    final raw = config.address?.rawAddress ?? const <int>[];
    final family = config.address == null ? 0 : (raw.length == 4 ? 4 : 6);
    var high = 0;
    var low = 0;
    for (var i = 0; i < raw.length; i++) {
      if (raw.length == 16 && i < 8) {
        high = (high << 8) | raw[i];
      } else {
        low = (low << 8) | raw[i];
      }
    }
    final tls = config.tls;
    if (tls != null) {
      final tlsConfig = _tlsConfig(tls);
      try {
        return _serverOrThrow(
          rustHttpBindTls(
            config.port,
            sendPort,
            config.maxBodySize,
            config.maxMultipartSize,
            config.bodyTimeout.inMilliseconds,
            config.minBodyBytesPerSecond,
            family,
            high,
            low,
            config.maxConnections ?? 0,
            config.idleTimeout.inMilliseconds,
            flags,
            tlsConfig,
          ),
          config,
        );
      } finally {
        // The bound server keeps its own reference.
        rustHttpTlsConfigFree(tlsConfig);
      }
    }
    final handle = rustHttpBind(
      config.port,
      sendPort,
      config.maxBodySize,
      config.maxMultipartSize,
      config.bodyTimeout.inMilliseconds,
      config.minBodyBytesPerSecond,
      family,
      high,
      low,
      config.maxConnections ?? 0,
      config.idleTimeout.inMilliseconds,
      flags,
    );
    return _serverOrThrow(handle, config);
  }

  /// A native TLS configuration of [tls], to be freed with
  /// `rustHttpTlsConfigFree`. Throws a [TlsException] for PEM that Rust
  /// cannot use.
  static int _tlsConfig(RustHttpTls tls) {
    final certificate = _copyToNative(tls.certificateChain);
    final key = _copyToNative(tls.privateKey);
    try {
      final config = rustHttpTlsConfig(
        certificate.$1,
        tls.certificateChain.length,
        key.$1,
        tls.privateKey.length,
      );
      if (config > 0) return config;
      throw TlsException(switch (config) {
        _tlsBadCertificate =>
          'rust_http: the certificate chain is missing or not valid PEM',
        _tlsBadKey => 'rust_http: the private key is missing or not valid PEM',
        _ =>
          'rust_http: the private key does not fit the certificate, '
              'or the certificate is not usable',
      });
    } finally {
      rustHttpFree(certificate.$1, certificate.$2);
      // Key bytes are secret: zero them before they go back.
      key.$1.asTypedList(key.$2).fillRange(0, key.$2, 0);
      rustHttpFree(key.$1, key.$2);
    }
  }

  /// [bytes] in native memory, with its allocated size (at least 1).
  static (Pointer<Uint8>, int) _copyToNative(List<int> bytes) {
    final size = bytes.isEmpty ? 1 : bytes.length;
    final native = rustHttpAlloc(size);
    native.asTypedList(bytes.length).setAll(0, bytes);
    return (native, size);
  }

  /// `TlsConfigError` codes in `native/src/tls.rs`, negated.
  static const int _tlsBadCertificate = -1;
  static const int _tlsBadKey = -2;

  EngineServer _bindUnix(
    InternetAddress address,
    BindConfig config,
    int sendPort,
    int flags,
  ) {
    final path = utf8.encode(address.address);
    // At least one byte: an empty path is refused by Rust, not by alloc.
    final size = path.isEmpty ? 1 : path.length;
    final native = rustHttpAlloc(size);
    try {
      native.asTypedList(path.length).setAll(0, path);
      final handle = rustHttpBindUnix(
        native,
        path.length,
        sendPort,
        config.maxBodySize,
        config.maxMultipartSize,
        config.bodyTimeout.inMilliseconds,
        config.minBodyBytesPerSecond,
        config.maxConnections ?? 0,
        config.idleTimeout.inMilliseconds,
        flags,
      );
      return _serverOrThrow(handle, config);
    } finally {
      rustHttpFree(native, size);
    }
  }

  /// The server of a bind [handle], or the [SocketException] it reports.
  static EngineServer _serverOrThrow(int handle, BindConfig config) {
    if (handle > 0) return _FfiEngineServer(handle);
    if (handle == _bindUnsupported) {
      throw SocketException(
        'rust_http: Unix domain sockets are not supported on '
        '${Platform.operatingSystem}',
        address: config.address,
      );
    }
    final osError = handle <= -1000 ? -(handle + 1000) : 0;
    throw SocketException(
      'rust_http: bind failed ($handle)',
      osError: OSError('', osError),
      address: config.address,
      port: config.port,
    );
  }

  /// `BIND_UNSUPPORTED` in `native/src/ffi.rs`.
  static const int _bindUnsupported = -3;
}

final class _FfiEngineServer implements EngineServer {
  _FfiEngineServer(this._handle) : port = rustHttpBoundPort(_handle);

  /// Initial and resting size of the inbox.
  static const int _inboxCapacity = 1 << 18;

  /// Buffers above this size are shrunk after use.
  static const int _shrinkAbove = 1 << 20;

  final int _handle;
  final NativeRecordBuffer _inbox = NativeRecordBuffer(_inboxCapacity);

  @override
  final int port;

  @override
  InboundBatch? run(RecordBuffer answers, int length, Duration budget) {
    final out = answers as NativeRecordBuffer;
    var read = rustHttpRun(
      _handle,
      out.pointer,
      length,
      _inbox.pointer,
      _inbox.bytes.length,
      budget.inMicroseconds,
    );
    out.shrinkIfAbove(_shrinkAbove, FfiHttpEngine.outboundCapacity);
    while (read < 0) {
      // One record is bigger than the inbox.
      _inbox.ensureCapacity(-read);
      read = rustHttpRun(
        _handle,
        out.pointer,
        0,
        _inbox.pointer,
        _inbox.bytes.length,
        0,
      );
    }
    if (read == 0) return null;
    // A copy: the next call reuses the inbox, and requests keep views.
    final batch = InboundBatch(_inbox.bytes.sublist(0, read));
    _inbox.shrinkIfAbove(_shrinkAbove, _inboxCapacity);
    return batch;
  }

  @override
  void shutdown() => rustHttpShutdown(_handle);

  @override
  void unbind() {
    rustHttpUnbind(_handle);
    _inbox.free();
  }
}

/// Wraps native bodies as typed lists that free themselves.
final class _FinalizedBodies implements ExternalBodyResolver {
  const _FinalizedBodies();

  static final Pointer<NativeFinalizerFunction> _free =
      Native.addressOf<NativeFinalizerFunction>(rustHttpFreeBody);

  @override
  Uint8List resolve(int address, int token, int length) {
    return Pointer<Uint8>.fromAddress(address).asTypedList(
      length,
      finalizer: _free,
      token: Pointer<Void>.fromAddress(token),
    );
  }
}
