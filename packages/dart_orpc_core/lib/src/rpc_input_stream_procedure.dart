import 'dart:async';

import 'procedure_metadata.dart';
import 'rpc_cancellation.dart';
import 'rpc_context.dart';
import 'rpc_exception.dart';
import 'rpc_guard.dart';
import 'rpc_procedure.dart';

typedef RpcClientStreamHandler<I, O> = FutureOr<O> Function(
  RpcContext context,
  Stream<I> inputs,
);
typedef RpcBidiStreamHandler<I, O> = Stream<O> Function(
  RpcContext context,
  Stream<I> inputs,
);

/// A procedure whose client sends a stream of inputs: a client stream, which
/// answers with one output, or a bidirectional stream, which answers with a
/// stream.
///
/// [invokeInputStream] takes the raw JSON inputs and returns the encoded
/// outputs; a client stream's output stream has exactly one event. Guards run
/// before the first input is read and see no input. An input that does not
/// decode fails the whole call with `BAD_REQUEST`, rather than reaching the
/// handler as a stream error it might swallow.
abstract interface class RpcCallableInputStreamProcedure
    implements RegisteredRpcProcedure {
  Stream<Object?> invokeInputStream(
    RpcContext context,
    Stream<Object?> rawInputs,
  );
}

/// A procedure that reads a stream of inputs and answers with one output.
final class RpcClientStreamProcedure<I, O>
    implements RpcCallableInputStreamProcedure {
  const RpcClientStreamProcedure({
    required this.method,
    required this.metadata,
    required this.decodeInput,
    required this.encodeOutput,
    required this.handler,
    this.guards = const [],
  });

  @override
  final String method;
  @override
  final ProcedureMetadata metadata;
  final RpcInputDecoder<I> decodeInput;
  final RpcOutputEncoder<O> encodeOutput;
  final RpcClientStreamHandler<I, O> handler;
  @override
  final List<RpcGuard> guards;

  @override
  RpcProcedureKind get kind => RpcProcedureKind.clientStream;

  @override
  Stream<Object?> invokeInputStream(
    RpcContext context,
    Stream<Object?> rawInputs,
  ) => _invokeInputStream<I, O>(
    procedure: this,
    context: context,
    rawInputs: rawInputs,
    decodeInput: decodeInput,
    encodeOutput: encodeOutput,
    run: (guarded, inputs) =>
        Stream.fromFuture(Future.sync(() => handler(guarded, inputs))),
  );
}

/// A procedure that reads a stream of inputs and answers with a stream.
final class RpcBidiStreamProcedure<I, O>
    implements RpcCallableInputStreamProcedure {
  const RpcBidiStreamProcedure({
    required this.method,
    required this.metadata,
    required this.decodeInput,
    required this.encodeOutput,
    required this.handler,
    this.guards = const [],
  });

  @override
  final String method;
  @override
  final ProcedureMetadata metadata;
  final RpcInputDecoder<I> decodeInput;
  final RpcOutputEncoder<O> encodeOutput;
  final RpcBidiStreamHandler<I, O> handler;
  @override
  final List<RpcGuard> guards;

  @override
  RpcProcedureKind get kind => RpcProcedureKind.bidiStream;

  @override
  Stream<Object?> invokeInputStream(
    RpcContext context,
    Stream<Object?> rawInputs,
  ) => _invokeInputStream<I, O>(
    procedure: this,
    context: context,
    rawInputs: rawInputs,
    decodeInput: decodeInput,
    encodeOutput: encodeOutput,
    run: handler,
  );
}

/// Runs [procedure]'s guards, then [run] with the decoded inputs, and
/// returns its encoded outputs.
///
/// The call ends at the first failure from any side: a guard, an input that
/// does not decode, the handler, an output that does not encode, or the
/// context's cancellation. Ending it cancels both the handler's outputs and
/// the raw inputs.
///
/// The handler's inputs then just stop. They do not end, as that would look
/// like a complete upload, and do not fail, as nobody may listen for errors
/// by then and an uncaught one stops the server. A handler that waits for
/// them is garbage collected; the context's cancellation tells it to clean up.
Stream<Object?> _invokeInputStream<I, O>({
  required RegisteredRpcProcedure procedure,
  required RpcContext context,
  required Stream<Object?> rawInputs,
  required RpcInputDecoder<I> decodeInput,
  required RpcOutputEncoder<O> encodeOutput,
  required Stream<O> Function(RpcContext guarded, Stream<I> inputs) run,
}) {
  late final StreamController<Object?> outputs;
  StreamSubscription<O>? source;
  StreamSubscription<Object?>? rawSubscription;
  RpcCancellationRegistration? cancellation;
  var ended = false;
  var consumerCancelled = false;
  var cleanupErrorSent = false;

  Future<void> stopInputs() async {
    final subscription = rawSubscription;
    rawSubscription = null;
    await subscription?.cancel();
  }

  /// Cancels the raw inputs and the handler's outputs, once.
  Future<void>? stopped;
  Future<void> stop() =>
      stopped ??= Future.wait([stopInputs(), ?source?.cancel()]);

  Future<void> end([Object? error, StackTrace? stackTrace]) async {
    if (ended) return;
    ended = true;
    cancellation?.dispose();
    if (error != null) outputs.addError(error, stackTrace);
    try {
      await stop();
    } on Object catch (error, stackTrace) {
      // Nobody awaits this, so the handler's cleanup error goes the way of
      // its other errors. A consumer that cancelled gets it from there.
      if (!consumerCancelled) {
        cleanupErrorSent = true;
        outputs.addError(error, stackTrace);
      }
    }
    unawaited(outputs.close());
  }

  Stream<I> decodedInputs() {
    late final StreamController<I> inputs;
    inputs = StreamController<I>(
      onListen: () {
        rawSubscription = rawInputs.listen(
          (raw) {
            final I input;
            try {
              input = decodeInput(raw);
            } on Object catch (error, stackTrace) {
              unawaited(
                end(
                  error is RpcException
                      ? error
                      : RpcException.badRequest(
                          'Failed to decode RPC input for '
                          '"${procedure.method}".',
                        ),
                  stackTrace,
                ),
              );
              return;
            }
            inputs.add(input);
          },
          onError: end,
          onDone: () => unawaited(inputs.close()),
        );
      },
      onPause: () => rawSubscription?.pause(),
      onResume: () => rawSubscription?.resume(),
      onCancel: stopInputs,
    );
    return inputs.stream;
  }

  Future<void> start() async {
    try {
      context.cancellation.throwIfCancelled();
      final guarded = procedure.guards.isEmpty
          ? context
          : await runRpcGuards(
              procedure.guards,
              rpcContext: context,
              procedure: procedure.metadata,
            );
      context.cancellation.throwIfCancelled();
      if (ended) return;
      source = run(guarded, decodedInputs()).listen(
        (output) {
          if (ended) return;
          final Object? encoded;
          try {
            encoded = encodeOutput(output);
          } on Object catch (error, stackTrace) {
            unawaited(
              end(
                error is RpcException
                    ? error
                    : RpcException.internalError(
                        'Failed to encode RPC output for "${procedure.method}".',
                      ),
                stackTrace,
              ),
            );
            return;
          }
          outputs.add(encoded);
        },
        onError: end,
        onDone: end,
      );
      if (outputs.isPaused) source?.pause();
    } on Object catch (error, stackTrace) {
      await end(error, stackTrace);
    }
  }

  outputs = StreamController<Object?>(
    onListen: () {
      cancellation = context.cancellation.onCancel(
        () => unawaited(end(RpcException.cancelled())),
      );
      unawaited(start());
    },
    onPause: () => source?.pause(),
    onResume: () => source?.resume(),
    onCancel: () async {
      ended = true;
      consumerCancelled = true;
      cancellation?.dispose();
      try {
        await stop();
      } on Object {
        // Also runs when the stream is done, after its errors.
        if (!cleanupErrorSent) rethrow;
      }
    },
  );
  return outputs.stream;
}
