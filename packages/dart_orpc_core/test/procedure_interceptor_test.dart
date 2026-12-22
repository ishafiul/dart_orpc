import 'dart:async';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:test/test.dart';

const _metadata = ProcedureMetadata(
  rpcMethod: 'user.me',
  controllerNamespace: 'user',
  methodName: 'me',
  outputTypeCode: 'String',
);
const _key = RpcContextKey<String>('test.value');

void main() {
  Future<int> run(
    List<ProcedureInterceptor> interceptors,
    FutureOr<int> Function(RpcContext context) handler,
  ) => runProcedureInterceptors<int>(
    interceptors,
    rpcContext: RpcContext(headers: const {}),
    procedure: _metadata,
    input: 'input',
    handler: handler,
  );

  Stream<int> runStream(
    List<ProcedureInterceptor> interceptors,
    Stream<int> Function(RpcContext context) handler,
  ) => runProcedureStreamInterceptors<int>(
    interceptors,
    rpcContext: RpcContext(headers: const {}),
    procedure: _metadata,
    handler: handler,
  );

  group('Given two interceptors', () {
    test('When a call runs Then the first is outermost', () async {
      final order = <String>[];
      Future<Object?> track(
        String name,
        Future<Object?> Function() next,
      ) async {
        order.add('$name in');
        final output = await next();
        order.add('$name out');
        return output;
      }

      final output = await run(
        [
          _Interceptor((_, next) => track('a', next)),
          _Interceptor((_, next) => track('b', next)),
        ],
        (_) {
          order.add('handler');
          return 1;
        },
      );

      expect(output, 1);
      expect(order, ['a in', 'b in', 'handler', 'b out', 'a out']);
    });

    test('When the outer binds Then the inner and handler read it', () async {
      String? seenByInner;
      String? seenByHandler;

      await run(
        [
          _Interceptor((context, next) {
            context.bind(_key, 'bound');
            return next();
          }),
          _Interceptor((context, next) {
            seenByInner = context.rpcContext.binding(_key);
            return next();
          }),
        ],
        (context) {
          seenByHandler = context.binding(_key);
          return 1;
        },
      );

      expect(seenByInner, 'bound');
      expect(seenByHandler, 'bound');
    });
  });

  group('Given one interceptor', () {
    test('When it runs Then it gets the metadata and the input', () async {
      late ProcedureInterceptorContext seen;

      await run([
        _Interceptor((context, next) {
          seen = context;
          return next();
        }),
      ], (_) => 1);

      expect(seen.procedure, same(_metadata));
      expect(seen.input, 'input');
    });

    test(
      'When it returns another output Then the handler is skipped',
      () async {
        var called = false;

        final output = await run([_Interceptor((_, _) async => 7)], (_) {
          called = true;
          return 1;
        });

        expect(output, 7);
        expect(called, isFalse);
      },
    );

    test('When it calls next again Then the handler runs again', () async {
      var attempts = 0;

      final output = await run([
        _Interceptor((_, next) async {
          try {
            return await next();
          } on StateError {
            return next();
          }
        }),
      ], (_) => ++attempts == 1 ? throw StateError('first') : attempts);

      expect(output, 2);
    });

    test('When it throws synchronously Then the Future fails', () {
      expect(
        run([_Interceptor((_, _) => throw StateError('no'))], (_) => 1),
        throwsStateError,
      );
    });

    test('When it overrides nothing Then calls pass through', () async {
      const plain = _PassThrough();

      expect(await run([plain], (_) => 1), 1);
      expect(
        await runStream([plain], (_) => Stream.fromIterable([1, 2])).toList(),
        [1, 2],
      );
    });
  });

  group('Given an interceptor of a stream', () {
    test('When it maps the stream Then the outputs change', () async {
      final outputs = runStream([const _Doubler()], (context) {
        expect(context.binding(_key), 'bound');
        return Stream.fromIterable([1, 2]);
      });

      expect(await outputs.toList(), [2, 4]);
    });

    test('When the call is cancelled Then the handler stream is', () async {
      final cancelled = Completer<void>();
      late final StreamController<int> source;
      source = StreamController(
        onListen: () => source.add(1),
        onCancel: cancelled.complete,
      );
      addTearDown(source.close);

      await runStream([const _Doubler()], (_) => source.stream).first;

      await cancelled.future.timeout(const Duration(seconds: 5));
    });
  });
}

final class _Interceptor extends ProcedureInterceptor {
  const _Interceptor(this.run);

  final Future<Object?> Function(
    ProcedureInterceptorContext context,
    Future<Object?> Function() next,
  )
  run;

  @override
  Future<O> intercept<O>(
    ProcedureInterceptorContext context,
    Future<O> Function() next,
  ) => run(context, next).then((output) => output as O);
}

final class _PassThrough extends ProcedureInterceptor {
  const _PassThrough();
}

final class _Doubler extends ProcedureInterceptor {
  const _Doubler();

  @override
  Stream<O> interceptStream<O>(
    ProcedureInterceptorContext context,
    Stream<O> Function() next,
  ) {
    context.bind(_key, 'bound');
    return next().map((output) => (output as int) * 2 as O);
  }
}
