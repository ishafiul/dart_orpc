import 'dart:async';

import 'package:rust_http/src/http/receive_buffer.dart';
import 'package:test/test.dart';

// Each buffer goes away with its test.
// ignore_for_file: cancel_subscriptions

void main() {
  const half = ReceiveBuffer.limit ~/ 2;

  late List<bool> holds;
  late ReceiveBuffer<int> buffer;

  setUp(() {
    holds = [];
    buffer = ReceiveBuffer(sizeOf: (size) => size, onHold: holds.add);
  });

  group('Given a receive buffer', () {
    test('When nothing listens and it fills Then it holds once', () {
      buffer.add(half);
      expect(holds, isEmpty);

      buffer
        ..add(half)
        ..add(half);

      expect(holds, [true]);
      expect(buffer.isFull, isTrue);
    });

    test('When many empty events wait Then it holds too', () {
      for (var i = 0; i < 5000; i++) {
        buffer.add(0);
      }

      expect(holds, [true]);
    });

    test('When the listener catches up Then it reads on', () async {
      buffer
        ..add(half)
        ..add(half);
      final events = StreamIterator(buffer.stream);

      await events.moveNext();
      expect(holds, [true]);
      await events.moveNext();

      expect(holds, [true, false]);
      await events.cancel();
      expect(holds, [true, false]);
    });

    test('When a listener keeps up Then it never holds', () async {
      var received = 0;
      buffer.stream.listen((_) => received++);

      for (var i = 0; i < 10; i++) {
        buffer.add(ReceiveBuffer.limit * 2);
        await pumpEventQueue();
      }

      expect(received, 10);
      expect(holds, isEmpty);
    });

    test('When a listener pauses Then it holds what comes next', () async {
      final events = <int>[];
      final subscription = buffer.stream.listen(events.add)..pause();
      buffer.add(ReceiveBuffer.limit);
      expect(holds, [true]);

      subscription.resume();
      await pumpEventQueue();

      expect(events, [ReceiveBuffer.limit]);
      expect(holds, [true, false]);
    });

    test(
      'When the listener cancels Then it reads on and drops the rest',
      () async {
        final subscription = buffer.stream.listen(null)..pause();
        buffer.add(ReceiveBuffer.limit);

        await subscription.cancel();
        buffer.add(ReceiveBuffer.limit * 2);

        expect(holds, [true, false]);
        expect(buffer.isFull, isFalse);
      },
    );

    test('When it closes Then the listener still gets everything', () async {
      buffer
        ..add(ReceiveBuffer.limit)
        ..addError('cut')
        ..close()
        ..add(1);

      await expectLater(
        buffer.stream,
        emitsInOrder([ReceiveBuffer.limit, emitsError('cut'), emitsDone]),
      );
      expect(holds, [true], reason: 'there is nothing left to read');
    });
  });
}
