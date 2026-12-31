// The Dart half of the golden fixtures in test/fixtures/protocol/; the Rust
// half is native/src/protocol/fixtures.rs, which explains the files.
//
// After an intended layout change, rewrite outbound.bin with
// `RUST_HTTP_UPDATE_FIXTURES=1 dart test test/unit/protocol/fixtures_test.dart`.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:rust_http/src/ffi/native_library.dart';
import 'package:rust_http/src/http/headers/header_names.dart';
import 'package:rust_http/src/http/headers/request_headers.dart';
import 'package:rust_http/src/protocol/inbound_record.dart';
import 'package:rust_http/src/protocol/kinds.dart';
import 'package:rust_http/src/protocol/outbound_record_writer.dart';
import 'package:rust_http/src/protocol/record_buffer.dart';
import 'package:rust_http/src/websocket/rust_websocket.dart';
import 'package:test/test.dart';

const String _dir = 'test/fixtures/protocol';

/// The fake address and token of external bodies in inbound.bin.
const int _address = 0x1111222233334444;
const int _token = 0x5555666677778888;
const int _big = 64 * 1024;

void main() {
  group('inbound.bin from Rust', () {
    late List<InboundRecord> records;
    late _RecordingBodies bodies;

    setUpAll(() {
      bodies = _RecordingBodies();
      final batch = File('$_dir/inbound.bin').readAsBytesSync();
      records = InboundBatchReader(bodies).read(batch);
    });

    test('has every record, in order', () {
      expect(records.map((r) => (r.runtimeType, r.id)), [
        (RequestRecord, 7),
        (RequestRecord, 8),
        (RequestRecord, 9),
        (RequestRecord, 11),
        (RequestBodyRecord, 11),
        (RequestBodyRecord, 11),
        (RequestBodyRecord, 11),
        (WebSocketRecord, 9),
        (WebSocketRecord, 9),
        (WebSocketRecord, 9),
        (StreamProgressRecord, 12),
        (StreamProgressRecord, 12),
        (RequestGoneRecord, 13),
      ]);
    });

    test('a whole request with known and unknown headers', () {
      final request = records[0] as RequestRecord;
      final headers = RequestHeaders(request.rawHeaders, http10: true);

      expect(request.method, 'POST');
      expect(request.target, '/a?b=1');
      expect(headers.value('user-agent'), 'ua');
      expect(headers.value('x-test'), 'Yes');
      expect(headers.value('content-length'), '2');
      expect(utf8.decode(request.body), 'hi');
      expect(request.remoteIp, [...List.filled(10, 0), 255, 255, 127, 0, 0, 1]);
      expect(request.remotePort, 8080);
      expect(request.http10, isTrue);
      expect(request.isWebSocketUpgrade, isFalse);
      expect(request.streamingBody, isFalse);
    });

    test('a big body comes as a reference to native memory', () {
      final request = records[1] as RequestRecord;

      expect(request.method, 'PUT');
      expect(request.http10, isFalse);
      expect(bodies.resolved.first, (_address, _token, _big));
      expect(request.body, _RecordingBodies.marker);
    });

    test('a WebSocket upgrade from IPv6 with an escaped target', () {
      final request = records[2] as RequestRecord;

      expect(request.method, 'GET');
      expect(request.target, '/ws/%C3%A9');
      expect(request.isWebSocketUpgrade, isTrue);
      expect(request.remoteIp, [...List.filled(15, 0), 1]);
      expect(request.remotePort, 443);
      expect(request.body, isEmpty);
    });

    test('a streamed body: head, chunks, end', () {
      final head = records[3] as RequestRecord;
      final small = records[4] as RequestBodyRecord;
      final big = records[5] as RequestBodyRecord;
      final end = records[6] as RequestBodyRecord;

      expect(head.target, '/stream');
      expect(head.streamingBody, isTrue);
      expect(head.body, isEmpty);
      expect((utf8.decode(small.bytes), small.status), ('abc', null));
      expect(small.isExternal, isFalse);
      expect(big.isExternal, isTrue);
      expect(big.status, isNull);
      expect(bodies.resolved.last, (_address, _token, _big));
      expect(end.bytes, isEmpty);
      expect(end.status, 413);
    });

    test('WebSocket, stream and gone records', () {
      final text = records[7] as WebSocketRecord;
      final binary = records[8] as WebSocketRecord;
      final closed = records[9] as WebSocketRecord;

      expect(
        (text.kind, utf8.decode(text.payload)),
        (InboundKind.webSocketText, 'hi'),
      );
      expect(binary.kind, InboundKind.webSocketBinary);
      expect(binary.payload, [1, 2, 3]);
      expect(
        (closed.kind, closed.closeCode, utf8.decode(closed.payload)),
        (InboundKind.webSocketClosed, 1001, 'bye'),
      );
      expect((records[10] as StreamProgressRecord).sentBytes, 99);
      expect((records[11] as StreamProgressRecord).clientGone, isTrue);
      expect(records[12], isA<RequestGoneRecord>());
    });
  });

  test('outbound.bin is what OutboundRecordWriter writes', () {
    final writer = OutboundRecordWriter(HeapRecordBuffer());
    // The same calls the server makes for each kind.
    final answer = writer.start(1, 200, OutboundKind.answer);
    writer
      ..headerLine('content-type', 'text/plain')
      ..headerBytes(latin1.encode('x-a: b\r\n'))
      ..addFlags(answer, AnswerFlags.gzip | AnswerFlags.connectionClose)
      ..finish(answer, utf8.encode('ok'));
    writer
      ..finish(
        writer.start(2, 200, OutboundKind.streamStart),
        utf8.encode('first'),
        prefix: 5,
      )
      ..finish(writer.start(5, 0, OutboundKind.streamPart), utf8.encode('more'))
      ..finish(writer.start(5, 1, OutboundKind.streamEnd), const <int>[])
      ..finish(
        writer.start(3, 101, OutboundKind.webSocketAccept),
        _words([9, 1 << 20]),
      )
      ..finish(writer.start(9, 0, OutboundKind.webSocketText), [104, 105])
      ..finish(writer.start(9, 0, OutboundKind.webSocketBinary), [1, 2, 3])
      ..finish(
        writer.start(9, 1000, OutboundKind.webSocketClose),
        utf8.encode('bye'),
      )
      ..finish(writer.start(123, 0, OutboundKind.webSocketAck), const <int>[])
      ..finish(
        writer.start(9, 0, OutboundKind.webSocketPingInterval),
        _words([30000]),
      )
      ..finish(writer.start(9, 1, OutboundKind.webSocketHold), const <int>[])
      ..finish(writer.start(7, 0, OutboundKind.requestBodyHold), const <int>[]);
    final bytes = writer.buffer.bytes.sublist(0, writer.length);

    final file = File('$_dir/outbound.bin');
    if (Platform.environment.containsKey('RUST_HTTP_UPDATE_FIXTURES')) {
      file.writeAsBytesSync(bytes);
    }
    expect(
      bytes,
      file.readAsBytesSync(),
      reason:
          'outbound.bin differs from what Dart writes now; see the top of '
          'this file',
    );
  });

  test('constants.txt from Rust matches the Dart constants', () {
    final rust = {
      for (final line in File('$_dir/constants.txt').readAsLinesSync())
        if (line.isNotEmpty) line.split('=')[0]: int.parse(line.split('=')[1]),
    };
    final dart = <String, int>{
      'abi_version': NativeLibraryLoader.expectedAbiVersion,
      'inbound_head_len': inboundHeadLength,
      'outbound_head_len': outboundHeadLength,
      'external_body_len': externalBodyLength,
      'request_flags.http10': RequestFlags.http10,
      'request_flags.webSocketUpgrade': RequestFlags.webSocketUpgrade,
      'request_flags.externalBody': RequestFlags.externalBody,
      'request_flags.streamingBody': RequestFlags.streamingBody,
      'request_flags.http2': RequestFlags.http2,
      'request_flags.kindShift': RequestFlags.kindShift,
      for (final kind in InboundKind.values)
        'inbound_kind.${kind.name}': kind.index,
      for (final kind in OutboundKind.values)
        'outbound_kind.${kind.name}': kind.wire,
      // Dart waits past the window, so Rust must report within it.
      'ws_sent_report': RustWebSocket.sendWindow ~/ 2,
      'answer_flags.gzip': AnswerFlags.gzip,
      'answer_flags.connectionClose': AnswerFlags.connectionClose,
      'header_names.known': HeaderNames.known,
    };

    expect(dart, rust);
  });
}

List<int> _words(List<int> words) {
  final data = ByteData(words.length * 8);
  for (var i = 0; i < words.length; i++) {
    data.setUint64(i * 8, words[i], Endian.little);
  }
  return data.buffer.asUint8List();
}

/// Records each external body it is asked for and returns [marker].
final class _RecordingBodies implements ExternalBodyResolver {
  static final Uint8List marker = Uint8List.fromList([42]);

  final List<(int, int, int)> resolved = [];

  @override
  Uint8List resolve(int address, int token, int length) {
    resolved.add((address, token, length));
    return marker;
  }
}
