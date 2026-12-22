import 'dart:async';

import 'procedure_metadata.dart';
import 'rpc_context.dart';

/// What an interceptor sees of a call: its context, its procedure and its
/// decoded input.
final class ProcedureInterceptorContext {
  ProcedureInterceptorContext({
    required RpcContext rpcContext,
    required this.procedure,
    this.input,
  }) : _rpcContext = rpcContext;

  RpcContext _rpcContext;

  /// The call's context, with the values the guards and the interceptors
  /// around this one bound.
  RpcContext get rpcContext => _rpcContext;

  /// The procedure's metadata, such as its name, tags and `RpcMetadata`
  /// annotations.
  final ProcedureMetadata procedure;

  /// The decoded and validated `@RpcInput`; `null` for a procedure that
  /// takes none, streams its inputs, or takes separate REST parameters.
  final Object? input;

  /// Binds [value] under [key] for the rest of the call: the interceptors
  /// inside this one and the handler read it with [RpcContext.binding].
  /// Bind before calling `next`.
  void bind<T extends Object>(RpcContextKey<T> key, T value) {
    _rpcContext = _rpcContext.copyWith(
      bindings: _rpcContext.bindings.withValue(key, value),
    );
  }
}

/// Runs around a procedure's handler, on every transport, for what a guard
/// cannot do: time or retry the call, cache its result, or change it.
///
/// Attach it with `@UseInterceptors` on a controller or a method. It runs
/// after the guards and after the input is decoded and validated, and gets
/// the handler's typed result before it is validated and encoded.
///
/// ```dart
/// final class CacheInterceptor extends ProcedureInterceptor {
///   final _results = <Object, Object?>{};
///
///   @override
///   Future<O> intercept<O>(
///     ProcedureInterceptorContext context,
///     Future<O> Function() next,
///   ) async {
///     final key = (context.procedure.rpcMethod, context.input);
///     if (_results[key] case final O cached) return cached;
///     return _results[key] = await next();
///   }
/// }
/// ```
abstract class ProcedureInterceptor {
  const ProcedureInterceptor();

  /// Runs a call that answers once: a unary or client-stream procedure.
  ///
  /// [next] runs the inner interceptors and the handler. Return its result,
  /// another [O], or throw, typically an `RpcException`. A unary call may run
  /// [next] more than once to retry; a client stream's inputs can be read
  /// only once.
  Future<O> intercept<O>(
    ProcedureInterceptorContext context,
    Future<O> Function() next,
  ) => next();

  /// Runs a call that answers with a stream: a server-stream or
  /// bidirectional procedure.
  ///
  /// It is called when the client subscribes. Cancelling the call cancels
  /// the returned stream, which must cancel [next]'s in turn, as `map`,
  /// `async*` and stream transformers do.
  Stream<O> interceptStream<O>(
    ProcedureInterceptorContext context,
    Stream<O> Function() next,
  ) => next();
}

/// Runs [handler] inside [interceptors], the first outermost. Generated code
/// calls it for each procedure with `@UseInterceptors`.
Future<O> runProcedureInterceptors<O>(
  List<ProcedureInterceptor> interceptors, {
  required RpcContext rpcContext,
  required ProcedureMetadata procedure,
  Object? input,
  required FutureOr<O> Function(RpcContext context) handler,
}) {
  Future<O> run(int index, RpcContext rpcContext) {
    if (index == interceptors.length) {
      return Future.sync(() => handler(rpcContext));
    }
    final context = ProcedureInterceptorContext(
      rpcContext: rpcContext,
      procedure: procedure,
      input: input,
    );
    // An interceptor that throws synchronously must still fail the Future,
    // so that one around it sees a single kind of failure.
    return Future.sync(
      () => interceptors[index].intercept<O>(
        context,
        () => run(index + 1, context.rpcContext),
      ),
    );
  }

  return run(0, rpcContext);
}

/// Runs [handler]'s stream inside [interceptors], as [runProcedureInterceptors]
/// does for a single result.
Stream<O> runProcedureStreamInterceptors<O>(
  List<ProcedureInterceptor> interceptors, {
  required RpcContext rpcContext,
  required ProcedureMetadata procedure,
  Object? input,
  required Stream<O> Function(RpcContext context) handler,
}) {
  Stream<O> run(int index, RpcContext rpcContext) {
    if (index == interceptors.length) return handler(rpcContext);
    final context = ProcedureInterceptorContext(
      rpcContext: rpcContext,
      procedure: procedure,
      input: input,
    );
    return interceptors[index].interceptStream<O>(
      context,
      () => run(index + 1, context.rpcContext),
    );
  }

  return run(0, rpcContext);
}
