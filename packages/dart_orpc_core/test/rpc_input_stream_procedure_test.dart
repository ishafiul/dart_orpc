import 'dart:async';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:test/test.dart';

ProcedureMetadata _metadata(String method, RpcProcedureKind kind) =>
    ProcedureMetadata(
      rpcMethod: method,
      controllerNamespace: method.split('.').first,
      methodName: method.split('.').last,
      outputTypeCode: 'int',
      kind: kind,
    );

int _decodeInt(Object? raw) =>
    raw is int ? raw : throw const FormatException('not an int');

final class _DenyGuard implements RpcGuard {
  @override
  void canActivate(RpcGuardContext context) =>
      throw RpcException.forbidden('no');
}

void main() {
  final context = RpcContext(headers: const {});

  group('Given a cancelled client-stream call', () {
    late Completer<void> release;
    late StreamController<Object?> inputs;

    setUp(() {
      release = Completer();
      inputs = StreamController();
    });

    Future<bool> cancelCompletes(
      Future<int> Function(Stream<int> inputs) handler,
    ) async {
      final subscription =
          RpcProcedureRegistry([
                RpcClientStreamProcedure<int, int>(
                  method: 'files.upload',
                  metadata: _metadata(
                    'files.upload',
                    RpcProcedureKind.clientStream,
                  ),
                  decodeInput: _decodeInt,
                  encodeOutput: (count) => count,
                  handler: (_, inputs) => handler(inputs),
                ),
              ])
              .dispatchInputStream(context, 'files.upload', inputs.stream)
              .listen(null);
      inputs.add(1);
      await pumpEventQueue();
      var completed = false;
      final cancelled = subscription.cancel().then((_) => completed = true);
      await pumpEventQueue();
      final early = completed;
      release.complete();
      if (!early) await cancelled.timeout(const Duration(seconds: 5));
      return early;
    }

    test('When its handler still works Then cancelling completes once it '
        'ends', () async {
      final early = await cancelCompletes((inputs) async {
        await release.future;
        return 1;
      });

      expect(early, isFalse);
    });

    test('When its handler works on an input it read Then cancelling waits '
        'for it', () async {
      final early = await cancelCompletes((inputs) async {
        await for (final _ in inputs) {
          await release.future;
          break;
        }
        return 1;
      });

      expect(early, isFalse);
    });

    test('When its handler only waits for the next input Then cancelling '
        'completes', () async {
      final early = await cancelCompletes((inputs) => inputs.length);

      expect(early, isTrue);
    });
  });

  group('Given a client-stream procedure that commits its upload', () {
    for (final (name, breakUpload, code) in [
      (
        'an input does not decode',
        (StreamController<Object?> inputs, RpcCancellationSource _) =>
            inputs.add('two'),
        RpcErrorCode.badRequest,
      ),
      (
        'the inputs fail',
        (StreamController<Object?> inputs, RpcCancellationSource _) =>
            inputs.addError(RpcException.conflict('lost')),
        RpcErrorCode.conflict,
      ),
      (
        'the call is cancelled',
        (StreamController<Object?> _, RpcCancellationSource call) =>
            call.cancel(),
        RpcErrorCode.cancelled,
      ),
    ]) {
      test('When $name Then the procedure does not take the upload for a '
          'complete one', () async {
        final received = <int>[];
        var committed = false;
        final registry = RpcProcedureRegistry([
          RpcClientStreamProcedure<int, int>(
            method: 'files.upload',
            metadata: _metadata('files.upload', RpcProcedureKind.clientStream),
            decodeInput: _decodeInt,
            encodeOutput: (count) => count,
            handler: (_, inputs) async {
              await inputs.forEach(received.add);
              committed = true;
              return received.length;
            },
          ),
        ]);
        final inputs = StreamController<Object?>();
        final call = RpcCancellationSource();
        final result = registry
            .dispatchInputStream(
              context.copyWith(cancellation: call.signal),
              'files.upload',
              inputs.stream,
            )
            .toList();
        inputs.add(1);
        await pumpEventQueue();
        expect(received, [1]);

        breakUpload(inputs, call);

        await expectLater(
          result,
          throwsA(isA<RpcException>().having((e) => e.code, 'code', code)),
        );
        await pumpEventQueue();
        expect(committed, isFalse);
        expect(inputs.hasListener, isFalse);
      });
    }
  });

  group('Given a client-stream procedure that sums its inputs', () {
    late RpcProcedureRegistry registry;

    setUp(() {
      registry = RpcProcedureRegistry([
        RpcClientStreamProcedure<int, int>(
          method: 'math.sum',
          metadata: _metadata('math.sum', RpcProcedureKind.clientStream),
          decodeInput: _decodeInt,
          encodeOutput: (sum) => sum,
          handler: (_, inputs) => inputs.fold(0, (sum, value) => sum + value),
        ),
      ]);
    });

    test('When inputs arrive Then it answers once after they end', () async {
      final outputs = await registry
          .dispatchInputStream(
            context,
            'math.sum',
            Stream.fromIterable([1, 2, 3]),
          )
          .toList();

      expect(outputs, [6]);
    });

    test('When an input does not decode Then the call fails with BAD_REQUEST and stops reading', () async {
      final inputs = StreamController<Object?>();

      final result = registry
          .dispatchInputStream(context, 'math.sum', inputs.stream)
          .toList();
      inputs
        ..add(1)
        ..add('two');

      await expectLater(
        result,
        throwsA(
          isA<RpcException>().having(
            (e) => e.code,
            'code',
            RpcErrorCode.badRequest,
          ),
        ),
      );
      await pumpEventQueue();
      expect(inputs.hasListener, isFalse);
    });

    test('When the method is not registered Then it is NOT_FOUND', () {
      expect(
        registry
            .dispatchInputStream(context, 'math.missing', const Stream.empty())
            .toList(),
        throwsA(
          isA<RpcException>().having(
            (e) => e.code,
            'code',
            RpcErrorCode.notFound,
          ),
        ),
      );
    });
  });

  group('Given a bidirectional procedure that echoes doubled inputs', () {
    late RpcProcedureRegistry registry;
    late bool handlerRan;

    RpcProcedureRegistry build({List<RpcGuard> guards = const []}) =>
        RpcProcedureRegistry([
          RpcBidiStreamProcedure<int, int>(
            method: 'math.double',
            metadata: _metadata('math.double', RpcProcedureKind.bidiStream),
            decodeInput: _decodeInt,
            encodeOutput: (value) => value,
            guards: guards,
            handler: (_, inputs) {
              handlerRan = true;
              return inputs.map((value) => value * 2);
            },
          ),
          RpcUnaryProcedure<Object?, int>(
            method: 'math.one',
            metadata: _metadata('math.one', RpcProcedureKind.unary),
            decodeInput: (raw) => raw,
            encodeOutput: (value) => value,
            handler: (_, _) => 1,
          ),
        ]);

    setUp(() {
      handlerRan = false;
      registry = build();
    });

    test('When inputs arrive Then each output follows its input', () async {
      final inputs = StreamController<Object?>();
      final outputs = <Object?>[];
      final done = registry
          .dispatchInputStream(context, 'math.double', inputs.stream)
          .listen(outputs.add)
          .asFuture<void>();

      inputs.add(1);
      await pumpEventQueue();
      expect(outputs, [2]);
      inputs.add(5);
      await inputs.close();
      await done;

      expect(outputs, [2, 10]);
    });

    test('When a guard refuses Then the handler never runs', () async {
      registry = build(guards: [_DenyGuard()]);

      await expectLater(
        registry
            .dispatchInputStream(context, 'math.double', Stream.value(1))
            .toList(),
        throwsA(
          isA<RpcException>().having(
            (e) => e.code,
            'code',
            RpcErrorCode.forbidden,
          ),
        ),
      );
      expect(handlerRan, isFalse);
    });

    test(
      'When the consumer cancels Then the inputs are cancelled too',
      () async {
        final inputs = StreamController<Object?>();
        final subscription = registry
            .dispatchInputStream(context, 'math.double', inputs.stream)
            .listen((_) {});
        inputs.add(1);
        await pumpEventQueue();

        await subscription.cancel();

        expect(inputs.hasListener, isFalse);
      },
    );

    test(
      'When the context is cancelled Then the call fails with CANCELLED',
      () async {
        final source = RpcCancellationSource();
        final inputs = StreamController<Object?>();
        final result = registry
            .dispatchInputStream(
              context.copyWith(cancellation: source.signal),
              'math.double',
              inputs.stream,
            )
            .toList();
        await pumpEventQueue();

        source.cancel();

        await expectLater(
          result,
          throwsA(
            isA<RpcException>().having(
              (e) => e.code,
              'code',
              RpcErrorCode.cancelled,
            ),
          ),
        );
        expect(inputs.hasListener, isFalse);
      },
    );

    test('When a unary method is dispatched as an input stream Then it is BAD_REQUEST naming the kind', () {
      expect(
        registry
            .dispatchInputStream(context, 'math.one', const Stream.empty())
            .toList(),
        throwsA(
          isA<RpcException>().having(
            (e) => e.message,
            'message',
            'RPC procedure "math.one" is unary, not a client or bidirectional stream call.',
          ),
        ),
      );
    });
  });
}
