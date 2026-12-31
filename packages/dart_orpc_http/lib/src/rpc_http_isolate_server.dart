import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'rpc_http_app.dart';
import 'rpc_http_server.dart';
import 'rpc_http_options.dart';

/// Reports an uncaught error of a worker of [RpcHttpIsolateServer].
typedef RpcHttpWorkerErrorHandler = void Function(
  Object error,
  StackTrace stackTrace,
);

/// How [RpcHttpIsolateServer] replaces a worker after an uncaught error.
final class RpcHttpWorkerRestartOptions {
  const RpcHttpWorkerRestartOptions({
    this.maxRestarts = 5,
    this.window = const Duration(minutes: 1),
    this.drainPeriod = const Duration(seconds: 30),
  });

  /// The most restarts of all workers together within [window], 5 by
  /// default. One more error stops the server. With 0 the first error does.
  final int maxRestarts;

  /// The time in which [maxRestarts] are counted.
  final Duration window;

  /// How long the active requests of a replaced worker, or of all workers
  /// when the server stops because of an error, may take to finish.
  final Duration drainPeriod;
}

/// Boots independent apps; limits, metrics, and DI singletons are worker-local.
/// Factories must be sendable: prefer top-level functions without captured resources.
final class RpcHttpIsolateServer {
  RpcHttpIsolateServer._(
    this._restart,
    this._onWorkerError,
    this._startupTimeout,
  );

  static const Duration _failedStartDelay = Duration(seconds: 1);

  final RpcHttpWorkerRestartOptions _restart;
  final RpcHttpWorkerErrorHandler? _onWorkerError;
  final Duration _startupTimeout;

  /// The workers that serve new connections.
  final List<_HttpWorker> _workers = [];

  /// Replacements that are not serving yet.
  final Set<_HttpWorker> _starting = {};

  /// Replaced workers that finish their active requests.
  final Set<_HttpWorker> _retiring = {};
  final Set<Future<void>> _replacements = {};
  final List<Duration> _restartTimes = [];
  final Stopwatch _clock = Stopwatch()..start();
  final Completer<void> _closeRequested = Completer<void>();
  final Completer<void> _done = Completer<void>();
  Future<void>? _closing;
  Object? _failure;
  StackTrace? _failureStack;
  bool _started = false;
  late final _WorkerStart _configuration;
  late final int port;
  late final InternetAddress address;

  int get workerCount => _workers.length;

  /// Completes on shutdown. Fails when the server stopped because of too many
  /// worker errors or a worker isolate that died, and on cleanup failures.
  Future<void> get done => _done.future;

  /// Starts [workers] isolates that each create an app and serve
  /// [hostname]:[port] together. With [unixSocketPath], they serve that
  /// Unix domain socket instead (see [RpcHttpApp.listenUnix]); [port] and
  /// [hostname] are then ignored. With [tls], every worker serves HTTPS.
  ///
  /// An uncaught error in a worker, such as a forgotten future that throws,
  /// goes to [onWorkerError], or to stderr without it. A new worker then
  /// takes over, and the old one finishes its active requests. [restart]
  /// limits this; past the limit the server drains, stops, and fails [done].
  static Future<RpcHttpIsolateServer> start({
    required FutureOr<RpcHttpApp> Function() createApp,
    required int port,
    required int workers,
    String hostname = '0.0.0.0',
    String? unixSocketPath,
    Duration startupTimeout = const Duration(seconds: 30),
    FutureOr<void> Function(RpcHttpApp app)? disposeApp,
    RpcHttpTls? tls,
    RpcHttpWorkerRestartOptions restart = const RpcHttpWorkerRestartOptions(),
    RpcHttpWorkerErrorHandler? onWorkerError,
  }) async {
    if (workers <= 0) throw ArgumentError.value(workers, 'workers');
    if (tls != null && unixSocketPath != null) {
      throw ArgumentError.value(
        unixSocketPath,
        'unixSocketPath',
        'TLS is not supported on Unix domain sockets',
      );
    }
    if (port < 0 || port > 65535) throw ArgumentError.value(port, 'port');
    if (startupTimeout <= Duration.zero) {
      throw ArgumentError.value(startupTimeout, 'startupTimeout');
    }
    if (restart.maxRestarts < 0) {
      throw ArgumentError.value(restart.maxRestarts, 'restart.maxRestarts');
    }
    if (restart.window <= Duration.zero) {
      throw ArgumentError.value(restart.window, 'restart.window');
    }
    if (restart.drainPeriod < Duration.zero) {
      throw ArgumentError.value(restart.drainPeriod, 'restart.drainPeriod');
    }
    final server = RpcHttpIsolateServer._(
      restart,
      onWorkerError,
      startupTimeout,
    );
    // Keep failure observable through done without an unhandled async error when
    // callers only await close or a startup failure.
    unawaited(
      server.done.then<void>((_) {}, onError: (Object _, StackTrace _) {}),
    );
    try {
      for (var index = 0; index < workers; index++) {
        final worker = await _HttpWorker.spawn(
          index == 0
              ? _WorkerStart(
                  createApp,
                  disposeApp,
                  hostname,
                  port,
                  unixSocketPath,
                  tls,
                )
              : server._configuration,
          index,
          server,
        );
        server._workers.add(worker);
        final ready = await worker.ready.timeout(startupTimeout);
        if (index == 0) {
          server.port = ready.port;
          server.address = unixSocketPath == null
              ? InternetAddress(ready.address)
              : InternetAddress(unixSocketPath, type: InternetAddressType.unix);
          server._configuration = _WorkerStart(
            createApp,
            disposeApp,
            server.address.address,
            server.port,
            unixSocketPath,
            tls,
          );
        }
        final failure = server._failure;
        if (failure != null) {
          Error.throwWithStackTrace(
            failure,
            server._failureStack ?? StackTrace.current,
          );
        }
      }
      server._started = true;
      return server;
    } catch (error, stack) {
      server._recordFailure(error, stack);
      await server.close(force: true).catchError((Object _) {});
      Error.throwWithStackTrace(error, stack);
    }
  }

  Future<void> close({
    Duration gracePeriod = const Duration(seconds: 30),
    bool force = false,
  }) {
    if (gracePeriod < Duration.zero) {
      throw ArgumentError.value(gracePeriod, 'gracePeriod');
    }
    return _closing ??= _close(gracePeriod: gracePeriod, force: force);
  }

  void _recordFailure(Object error, StackTrace stack) {
    _failure ??= error;
    _failureStack ??= stack;
  }

  void _report(Object error, StackTrace stack) {
    final handler = _onWorkerError;
    if (handler == null) {
      stderr.writeln('Uncaught error in an HTTP worker: $error\n$stack');
    } else {
      handler(error, stack);
    }
  }

  /// [worker] had an uncaught error but still serves.
  void _workerErrored(_HttpWorker worker, Object error, StackTrace stack) {
    if (!_started) {
      _recordFailure(error, stack);
      return;
    }
    // Replace it first: the handler is app code and may throw.
    if (_closing == null && _workers.contains(worker) && !worker.replacing) {
      worker.replacing = true;
      final replacement = _replace(worker, error, stack);
      _replacements.add(replacement);
      unawaited(
        replacement.whenComplete(() => _replacements.remove(replacement)),
      );
    }
    _report(error, stack);
  }

  /// [worker] could not start, died, or did not clean up.
  void _workerFailed(_HttpWorker worker, Object error, StackTrace stack) {
    // _replace gets this error from worker.ready.
    if (_starting.contains(worker)) return;
    if (_retiring.contains(worker)) {
      _report(error, stack);
      return;
    }
    if (_started && _closing == null) {
      // The native listener of a dead isolate is not released, so a
      // replacement would share its connections with nobody.
      _stopAfter(error, stack);
      _report(error, stack);
    } else {
      _recordFailure(error, stack);
    }
  }

  void _stopAfter(Object error, StackTrace stack) {
    _recordFailure(error, stack);
    unawaited(
      close(gracePeriod: _restart.drainPeriod).catchError((Object _) {}),
    );
  }

  bool _takeRestart() {
    final now = _clock.elapsed;
    _restartTimes.removeWhere((time) => now - time >= _restart.window);
    if (_restartTimes.length >= _restart.maxRestarts) return false;
    _restartTimes.add(now);
    return true;
  }

  /// Starts a worker in place of [old], which serves until then.
  Future<void> _replace(_HttpWorker old, Object error, StackTrace stack) async {
    var lastError = error;
    var lastStack = stack;
    while (_closing == null) {
      if (!_takeRestart()) {
        _stopAfter(lastError, lastStack);
        return;
      }
      _HttpWorker? next;
      try {
        next = await _HttpWorker.spawn(_configuration, old.index, this);
        _starting.add(next);
        if (_closing == null) await next.ready.timeout(_startupTimeout);
        if (_closing != null) {
          await next.stop(gracePeriod: Duration.zero, force: true);
          return;
        }
        _starting.remove(next);
        _workers[_workers.indexOf(old)] = next;
        _retire(old);
        return;
      } catch (error, stack) {
        await next?.stop(gracePeriod: Duration.zero, force: true);
        if (_closing != null) return;
        lastError = error;
        lastStack = stack;
        scheduleMicrotask(() => _report(error, stack));
        await Future.any([
          Future<void>.delayed(_failedStartDelay),
          _closeRequested.future,
        ]);
      } finally {
        _starting.remove(next);
      }
    }
  }

  void _retire(_HttpWorker worker) {
    _retiring.add(worker);
    unawaited(
      worker
          .stop(gracePeriod: _restart.drainPeriod, force: false)
          .whenComplete(() => _retiring.remove(worker)),
    );
  }

  Future<void> _close({
    required Duration gracePeriod,
    required bool force,
  }) async {
    _closeRequested.complete();
    try {
      await Future.wait([
        for (final worker in _workers)
          worker.stop(gracePeriod: gracePeriod, force: force),
        for (final worker in _starting)
          worker.stop(gracePeriod: Duration.zero, force: true),
        for (final worker in _retiring)
          worker.finishWithin(force ? Duration.zero : gracePeriod),
      ]);
      await Future.wait(_replacements.toList());
    } catch (error, stack) {
      _recordFailure(error, stack);
    }
    final failure = _failure;
    if (failure != null) {
      final stack = _failureStack ?? StackTrace.current;
      _done.completeError(failure, stack);
      Error.throwWithStackTrace(failure, stack);
    }
    _done.complete();
  }
}

final class _HttpWorker {
  _HttpWorker(this.index, this._server) {
    _subscription = _events.listen(_receive);
    unawaited(ready.then<void>((_) {}, onError: (Object _, StackTrace _) {}));
  }

  final int index;
  final RpcHttpIsolateServer _server;

  /// Whether a replacement is on its way.
  bool replacing = false;
  final ReceivePort _events = ReceivePort();
  final Completer<_WorkerReady> _ready = Completer<_WorkerReady>();
  final Completer<void> _exited = Completer<void>();
  late final StreamSubscription<Object?> _subscription;
  late final Isolate _isolate;
  SendPort? _commands;
  bool _stopping = false;
  bool _stopped = false;
  bool _failed = false;

  Future<_WorkerReady> get ready => _ready.future;

  static Future<_HttpWorker> spawn(
    _WorkerStart configuration,
    int index,
    RpcHttpIsolateServer server,
  ) async {
    final worker = _HttpWorker(index, server);
    try {
      worker._isolate = await Isolate.spawn(
        _serveWorker,
        (configuration, worker._events.sendPort),
        debugName: 'dart-orpc-http-$index',
        onError: worker._events.sendPort,
        onExit: worker._events.sendPort,
      );
      return worker;
    } catch (_) {
      await worker._subscription.cancel();
      worker._events.close();
      rethrow;
    }
  }

  void _fail(String message, String stack) {
    if (_failed) return;
    _failed = true;
    final error = RemoteError(message, stack);
    final trace = StackTrace.fromString(stack);
    if (!_ready.isCompleted) _ready.completeError(error, trace);
    _server._workerFailed(this, error, trace);
  }

  void _receive(Object? event) {
    switch (event) {
      case _WorkerReady():
        _commands = event.commands;
        _ready.complete(event);
      case _WorkerStopped():
        _stopped = true;
      case _WorkerError():
        _server._workerErrored(
          this,
          RemoteError(event.message, event.stack),
          StackTrace.fromString(event.stack),
        );
      case _WorkerFailure():
        _fail(event.message, event.stack);
      case [final String message, final String stack]:
        _fail(message, stack);
      case null:
        if (!_stopping || !_stopped) {
          _fail('HTTP worker exited unexpectedly.', '');
        }
        if (!_ready.isCompleted) {
          _ready.completeError(StateError('HTTP worker was stopped.'));
        }
        _exited.complete();
    }
  }

  Future<void>? _stop;

  Future<void> stop({required Duration gracePeriod, required bool force}) =>
      _stop ??= _stopOnce(gracePeriod: gracePeriod, force: force);

  /// Waits for a [stop] that already runs, and ends the isolate when it takes
  /// longer than [gracePeriod].
  Future<void> finishWithin(Duration gracePeriod) => _stop!.timeout(
    gracePeriod + const Duration(seconds: 1),
    onTimeout: () {
      _stopped = true;
      _isolate.kill(priority: Isolate.immediate);
      return _stop!;
    },
  );

  Future<void> _stopOnce({
    required Duration gracePeriod,
    required bool force,
  }) async {
    _stopping = true;
    if (!_exited.isCompleted) {
      final commands = _commands;
      if (commands != null) {
        commands.send(_StopWorker(gracePeriod, force));
      } else if (!_failed) {
        _stopped = true;
        _isolate.kill(priority: Isolate.immediate);
      }
      // A worker that failed before becoming ready is already unwinding and
      // disposing its app; let it exit within the bound below.
      // A blocked worker cannot receive shutdown commands. Bound shutdown even
      // when application cleanup hangs. Hard termination bypasses cleanup;
      // report failure so the caller can restart the process if needed.
      await _exited.future.timeout(
        (force ? Duration.zero : gracePeriod) + const Duration(seconds: 1),
        onTimeout: () {
          _server._workerFailed(
            this,
            TimeoutException('HTTP worker did not finish shutdown.'),
            StackTrace.current,
          );
          _stopped = true;
          _isolate.kill(priority: Isolate.immediate);
        },
      );
      await _exited.future;
    }
    await _subscription.cancel();
    _events.close();
  }
}

final class _WorkerStart {
  const _WorkerStart(
    this.createApp,
    this.disposeApp,
    this.hostname,
    this.port,
    this.unixSocketPath,
    this.tls,
  );
  final FutureOr<RpcHttpApp> Function() createApp;
  final FutureOr<void> Function(RpcHttpApp)? disposeApp;
  final String hostname;
  final int port;
  final String? unixSocketPath;
  final RpcHttpTls? tls;
}

final class _WorkerReady {
  const _WorkerReady(this.commands, this.port, this.address);
  final SendPort commands;
  final int port;
  final String address;
}

final class _StopWorker {
  const _StopWorker(this.gracePeriod, this.force);
  final Duration gracePeriod;
  final bool force;
}

/// An uncaught error of a worker that goes on serving.
final class _WorkerError {
  const _WorkerError(this.message, this.stack);
  final String message;
  final String stack;
}

final class _WorkerFailure {
  const _WorkerFailure(this.message, this.stack);
  final String message;
  final String stack;
}

final class _WorkerStopped {
  const _WorkerStopped();
}

Future<void> _serveWorker((_WorkerStart, SendPort) arguments) async {
  final fatal = Completer<_WorkerFailure>();
  await runZonedGuarded(() => _runWorker(arguments, fatal.future), (
    Object error,
    StackTrace stack,
  ) {
    if (!fatal.isCompleted) {
      fatal.complete(_WorkerFailure(error.toString(), stack.toString()));
    } else {
      arguments.$2.send(_WorkerError(error.toString(), stack.toString()));
    }
  });
  Isolate.exit();
}

Future<void> _runWorker(
  (_WorkerStart, SendPort) arguments,
  Future<_WorkerFailure> fatal,
) async {
  final (configuration, events) = arguments;
  final commands = ReceivePort();
  final stop = Completer<_StopWorker>();
  final commandSubscription = commands.listen((Object? command) {
    if (command is _StopWorker && !stop.isCompleted) stop.complete(command);
  });
  RpcHttpApp? app;
  RpcHttpServer? server;
  try {
    app = await Future.any<RpcHttpApp>([
      Future.sync(configuration.createApp),
      fatal.then(
        (failure) => throw RemoteError(failure.message, failure.stack),
      ),
    ]);
    server = await switch (configuration.unixSocketPath) {
      final path? => app.listenUnix(path, shared: true),
      null => app.listen(
        configuration.port,
        hostname: configuration.hostname,
        shared: true,
        tls: configuration.tls,
      ),
    };
    events.send(
      _WorkerReady(commands.sendPort, server.port, server.address.address),
    );
    unawaited(
      fatal.then(
        (failure) => events.send(_WorkerError(failure.message, failure.stack)),
      ),
    );
    // After an uncaught error too, it serves until the supervisor has a
    // replacement.
    final command = await stop.future;
    await server.close(gracePeriod: command.gracePeriod, force: command.force);
  } catch (error, stack) {
    events.send(_WorkerFailure(error.toString(), stack.toString()));
  } finally {
    try {
      await server?.close(force: true);
    } catch (error, stack) {
      events.send(_WorkerFailure(error.toString(), stack.toString()));
    }
    try {
      if (app != null) await configuration.disposeApp?.call(app);
    } catch (error, stack) {
      events.send(_WorkerFailure(error.toString(), stack.toString()));
    }
    await commandSubscription.cancel();
    commands.close();
  }
  events.send(const _WorkerStopped());
}
