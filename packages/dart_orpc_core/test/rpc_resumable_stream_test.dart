import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:test/test.dart';

void main() {
  group('Given a context', () {
    test('When nothing names a resume point Then there is no cursor', () {
      expect(RpcContext(headers: const {}).resumeCursor, isNull);
    });

    test('When an SSE client reconnects Then Last-Event-ID is the cursor', () {
      final context = RpcContext(headers: const {'Last-Event-ID': '41'});

      expect(context.resumeCursor, '41');
    });

    test('When a transport binds a cursor Then it wins over the header', () {
      final context = RpcContext(
        headers: const {'last-event-id': '41'},
        bindings: const RpcContextBindings.empty().withValue(
          rpcResumeCursorKey,
          '42',
        ),
      );

      expect(context.resumeCursor, '42');
    });
  });

  group('Given an encoded stream event', () {
    test('When its cursor is a string Then it is read as is', () {
      expect(rpcStreamCursorOf({'id': 'evt-7', 'x': 1}, 'id'), 'evt-7');
    });

    test('When its cursor is an integer Then it is read as digits', () {
      expect(rpcStreamCursorOf({'sequence': 7}, 'sequence'), '7');
    });

    for (final (name, event) in [
      ('missing', <String, Object?>{'other': 1}),
      ('null', <String, Object?>{'id': null}),
      ('a double', <String, Object?>{'id': 1.5}),
      ('empty', <String, Object?>{'id': ''}),
      ('multi-line', <String, Object?>{'id': 'a\nb'}),
      ('not an object', 'id'),
    ]) {
      test('When its cursor is $name Then reading it fails', () {
        expect(() => rpcStreamCursorOf(event, 'id'), throwsStateError);
      });
    }
  });

  test(
    'Given a registry When metadata is looked up Then it is found by method',
    () {
      const metadata = ProcedureMetadata(
        rpcMethod: 'todo.events',
        controllerNamespace: 'todo',
        methodName: 'events',
        outputTypeCode: 'TodoEventDto',
        kind: RpcProcedureKind.serverStream,
        resumeCursorKey: 'sequence',
      );
      final registry = RpcProcedureRegistry([
        RpcStreamProcedure<Null, int>(
          method: 'todo.events',
          metadata: metadata,
          decodeInput: (_) => null,
          encodeOutput: (output) => output,
          handler: (_, _) => const Stream.empty(),
        ),
      ]);

      expect(registry.metadataOf('todo.events')?.resumeCursorKey, 'sequence');
      expect(registry.metadataOf('todo.missing'), isNull);
    },
  );
}
