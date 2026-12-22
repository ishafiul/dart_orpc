import 'dart:async';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:test/test.dart';

/// An error that a handler's cleanup throws must come out of the stream: one
/// left uncaught would stop a server.
void main() {
  Stream<int> events() async* {
    try {
      for (var value = 0; ; value++) {
        yield value;
        await Future<void>.delayed(Duration.zero);
      }
    } finally {
      throw StateError('cleanup failed');
    }
  }

  ProcedureMetadata metadata(RpcProcedureKind kind) => ProcedureMetadata(
    rpcMethod: 'test.events',
    controllerNamespace: 'test',
    methodName: 'events',
    outputTypeCode: 'int',
    kind: kind,
  );

  final calls = <String, Stream<Object?> Function(RpcContext, int failAt)>{
    'server stream': (context, failAt) => RpcStreamProcedure<Object?, int>(
      method: 'test.events',
      metadata: metadata(RpcProcedureKind.serverStream),
      decodeInput: (input) => input,
      encodeOutput: (value) =>
          value == failAt ? throw RpcException.conflict('full') : value,
      handler: (_, _) => events(),
    ).invokeStream(context, null),
    'bidirectional stream': (context, failAt) =>
        RpcBidiStreamProcedure<Object?, int>(
          method: 'test.events',
          metadata: metadata(RpcProcedureKind.bidiStream),
          decodeInput: (input) => input,
          encodeOutput: (value) =>
              value == failAt ? throw RpcException.conflict('full') : value,
          handler: (_, _) => events(),
        ).invokeInputStream(context, const Stream.empty()),
  };

  Matcher rpcError(RpcErrorCode code) =>
      isA<RpcException>().having((error) => error.code, 'code', code);

  for (final MapEntry(key: name, value: call) in calls.entries) {
    group('Given a $name whose cleanup throws', () {
      test('When its context is cancelled Then the cleanup error follows the '
          'cancellation', () async {
        final cancellation = RpcCancellationSource();
        final errors = <Object>[];
        final done = Completer<void>();
        call(
          RpcContext(headers: const {}, cancellation: cancellation.signal),
          -1,
        ).listen(
          (_) => cancellation.cancel(),
          onError: (Object error) => errors.add(error),
          onDone: done.complete,
        );
        await done.future;

        expect(errors, [rpcError(RpcErrorCode.cancelled), isA<StateError>()]);
      });

      test('When an output fails to encode Then the cleanup error follows '
          'it', () async {
        final errors = <Object>[];
        final done = Completer<void>();
        call(RpcContext(headers: const {}), 1).listen(
          (_) {},
          onError: (Object error) => errors.add(error),
          onDone: done.complete,
        );
        await done.future;

        expect(errors, [rpcError(RpcErrorCode.conflict), isA<StateError>()]);
      });

      test('When the consumer cancels Then its cancel fails with the cleanup '
          'error', () async {
        final outputs = StreamIterator(call(RpcContext(headers: const {}), -1));
        await outputs.moveNext();

        await expectLater(outputs.cancel(), throwsStateError);
      });
    });
  }
}
