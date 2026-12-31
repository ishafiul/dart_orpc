import 'dart:async';

import 'procedure_metadata.dart';
import 'rpc_cancellation.dart';
import 'rpc_context.dart';
import 'rpc_error_code.dart';
import 'rpc_exception.dart';
import 'rpc_guard.dart';

// Preserve the asynchronous setup boundary without an empty guard pipeline.
final Future<void> _invocationReady = Future<void>.value();

typedef RpcInputDecoder<I> = I Function(Object? rawInput);
typedef RpcOutputEncoder<O> = Object? Function(O output);
typedef RpcHandler<I, O> = FutureOr<O> Function(RpcContext context, I input);
typedef RpcStreamHandler<I, O> = Stream<O> Function(
  RpcContext context,
  I input,
);
typedef RpcBeforeInvoke<I> = FutureOr<void> Function(
  RpcContext context,
  I input,
);

abstract interface class RegisteredRpcProcedure {
  String get method;
  ProcedureMetadata get metadata;
  RpcProcedureKind get kind;
  List<RpcGuard> get guards;
}

abstract interface class RpcCallableProcedure
    implements RegisteredRpcProcedure {
  @override
  RpcProcedureKind get kind => RpcProcedureKind.unary;

  Future<Object?> invoke(RpcContext context, Object? rawInput);
}

abstract interface class RpcCallableStreamProcedure
    implements RegisteredRpcProcedure {
  @override
  RpcProcedureKind get kind => RpcProcedureKind.serverStream;

  Stream<Object?> invokeStream(RpcContext context, Object? rawInput);
}

final class RpcUnaryProcedure<I, O> implements RpcCallableProcedure {
  const RpcUnaryProcedure({
    required this.method,
    required this.metadata,
    required this.decodeInput,
    required this.encodeOutput,
    required this.handler,
    this.guards = const [],
    this.beforeInvoke,
  });

  @override
  final String method;
  @override
  final ProcedureMetadata metadata;
  final RpcInputDecoder<I> decodeInput;
  final RpcOutputEncoder<O> encodeOutput;
  final RpcHandler<I, O> handler;
  @override
  final List<RpcGuard> guards;
  final RpcBeforeInvoke<I>? beforeInvoke;

  @override
  RpcProcedureKind get kind => RpcProcedureKind.unary;

  @override
  Future<Object?> invoke(RpcContext context, Object? rawInput) async {
    context.cancellation.throwIfCancelled();
    final input = _decode(rawInput);

    // The handler gets the context with what the guards bound.
    final RpcContext guarded;
    if (guards.isEmpty) {
      await _invocationReady;
      guarded = context;
    } else {
      guarded = await runRpcGuards(
        guards,
        rpcContext: context,
        procedure: metadata,
        input: input,
      );
    }

    context.cancellation.throwIfCancelled();
    final before = beforeInvoke;
    if (before != null) await before(guarded, input);
    context.cancellation.throwIfCancelled();
    final output = await handler(guarded, input);
    context.cancellation.throwIfCancelled();

    try {
      return encodeOutput(output);
    } on RpcException {
      rethrow;
    } catch (error, stackTrace) {
      Error.throwWithStackTrace(
        RpcException(
          code: RpcErrorCode.internalError,
          message: 'Failed to encode RPC response for "$method".',
          diagnostic: error,
        ),
        stackTrace,
      );
    }
  }

  I _decode(Object? rawInput) {
    try {
      return decodeInput(rawInput);
    } on RpcException {
      rethrow;
    } catch (_) {
      throw RpcException.badRequest(
        'Failed to decode RPC input for "$method".',
      );
    }
  }
}

typedef RpcProcedure<I, O> = RpcUnaryProcedure<I, O>;

final class RpcStreamProcedure<I, O> implements RpcCallableStreamProcedure {
  const RpcStreamProcedure({
    required this.method,
    required this.metadata,
    required this.decodeInput,
    required this.encodeOutput,
    required this.handler,
    this.guards = const [],
    this.beforeInvoke,
  });

  @override
  final String method;
  @override
  final ProcedureMetadata metadata;
  final RpcInputDecoder<I> decodeInput;
  final RpcOutputEncoder<O> encodeOutput;
  final RpcStreamHandler<I, O> handler;
  @override
  final List<RpcGuard> guards;
  final RpcBeforeInvoke<I>? beforeInvoke;

  @override
  RpcProcedureKind get kind => RpcProcedureKind.serverStream;

  @override
  Stream<Object?> invokeStream(RpcContext context, Object? rawInput) {
    late StreamController<Object?> controller;
    StreamSubscription<O>? source;
    RpcCancellationRegistration? cancellationRegistration;
    var consumerCancelled = false;
    var terminated = false;
    var cleanupErrorSent = false;

    Future<void> close() async {
      cancellationRegistration?.dispose();
      cancellationRegistration = null;
      if (!controller.isClosed) {
        await controller.close();
      }
    }

    Future<void> fail(Object error, [StackTrace? stackTrace]) async {
      if (terminated || consumerCancelled) {
        return;
      }
      terminated = true;
      cancellationRegistration?.dispose();
      cancellationRegistration = null;
      controller.addError(error, stackTrace);
      try {
        await source?.cancel();
      } on Object catch (error, stackTrace) {
        // Nobody awaits this, so the handler's cleanup error goes the way of
        // its other errors. A consumer that cancelled gets it from there.
        if (!consumerCancelled) {
          cleanupErrorSent = true;
          controller.addError(error, stackTrace);
        }
      }
      await close();
    }

    Future<void> cancelFromSignal() async {
      if (terminated || consumerCancelled) {
        return;
      }
      await fail(RpcException.cancelled());
    }

    Future<void> start() async {
      try {
        context.cancellation.throwIfCancelled();
        final input = _decode(rawInput);

        // The handler gets the context with what the guards bound.
        final RpcContext guarded;
        if (guards.isEmpty) {
          await _invocationReady;
          guarded = context;
        } else {
          guarded = await runRpcGuards(
            guards,
            rpcContext: context,
            procedure: metadata,
            input: input,
          );
        }

        context.cancellation.throwIfCancelled();
        final before = beforeInvoke;
        if (before != null) await before(guarded, input);
        context.cancellation.throwIfCancelled();
        if (consumerCancelled) {
          return;
        }

        source = handler(guarded, input).listen(
          (output) {
            if (terminated || consumerCancelled) {
              return;
            }
            try {
              context.cancellation.throwIfCancelled();
              controller.add(_encode(output));
            } on Object catch (error, stackTrace) {
              unawaited(fail(error, stackTrace));
            }
          },
          onError: (Object error, StackTrace stackTrace) {
            unawaited(fail(error, stackTrace));
          },
          onDone: () {
            if (!terminated && !consumerCancelled) {
              terminated = true;
              unawaited(close());
            }
          },
          cancelOnError: false,
        );
        if (consumerCancelled || terminated) {
          await source?.cancel();
        } else if (controller.isPaused) {
          source?.pause();
        }
      } on Object catch (error, stackTrace) {
        await fail(error, stackTrace);
      }
    }

    controller = StreamController<Object?>(
      onListen: () {
        cancellationRegistration = context.cancellation.onCancel(
          () => unawaited(cancelFromSignal()),
        );
        unawaited(start());
      },
      onPause: () => source?.pause(),
      onResume: () => source?.resume(),
      onCancel: () async {
        consumerCancelled = true;
        terminated = true;
        cancellationRegistration?.dispose();
        cancellationRegistration = null;
        try {
          await source?.cancel();
        } on Object {
          // Also runs when the stream is done, after its errors.
          if (!cleanupErrorSent) rethrow;
        }
      },
    );
    return controller.stream;
  }

  I _decode(Object? rawInput) {
    try {
      return decodeInput(rawInput);
    } on RpcException {
      rethrow;
    } catch (_) {
      throw RpcException.badRequest(
        'Failed to decode RPC input for "$method".',
      );
    }
  }

  Object? _encode(O output) {
    try {
      return encodeOutput(output);
    } on RpcException {
      rethrow;
    } catch (error, stackTrace) {
      Error.throwWithStackTrace(
        RpcException(
          code: RpcErrorCode.internalError,
          message: 'Failed to encode RPC stream event for "$method".',
          diagnostic: error,
        ),
        stackTrace,
      );
    }
  }
}
