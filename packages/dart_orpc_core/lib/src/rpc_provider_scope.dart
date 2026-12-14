import 'dart:async';

import 'rpc_disposable.dart';

/// A provider that must do asynchronous work, such as opening a database
/// connection, before anything uses it. The pair of [RpcDisposable].
///
/// The generated app calls [onInit] once, right after building the provider
/// and before building anything that depends on it, so dependencies are
/// always initialized first. App creation waits for it; if it throws, app
/// creation fails and the providers already built are disposed.
abstract interface class RpcInitializable {
  FutureOr<void> onInit();
}

/// The providers and controllers one generated container built, and so owns.
///
/// Generated code passes each one to [own] as it builds them, in dependency
/// order; [dispose] releases them in reverse. A provider supplied from
/// outside, such as a test override, is not owned: the scope neither
/// initializes nor disposes it.
final class RpcProviderScope {
  RpcProviderScope();

  final _owned = <Object>[];
  Future<void>? _disposing;

  /// Builds a container with [build] in a new scope. If [build] fails, for
  /// example because an [RpcInitializable.onInit] threw, everything owned so
  /// far is disposed before the error is rethrown.
  ///
  /// Disposal failures during that rollback are dropped: the error that
  /// stopped app creation is the one to report.
  static Future<T> build<T>(
    Future<T> Function(RpcProviderScope scope) build,
  ) async {
    final scope = RpcProviderScope();
    try {
      return await build(scope);
    } catch (_) {
      try {
        await scope.dispose();
      } on Object {
        // The build failure is rethrown instead.
      }
      rethrow;
    }
  }

  /// Takes ownership of [instance], then runs its [RpcInitializable.onInit],
  /// if it has one, and returns it.
  ///
  /// It is owned before it initializes, so a failed init still disposes it.
  Future<T> own<T extends Object>(T instance) async {
    if (_disposing != null) {
      throw StateError('This provider scope has been disposed.');
    }
    _owned.add(instance);
    if (instance is RpcInitializable) await instance.onInit();
    return instance;
  }

  /// Disposes every owned instance in reverse order of [own], once; later
  /// calls return the same future. See [disposeRpcProviders].
  Future<void> dispose() =>
      _disposing ??= disposeRpcProviders(_owned.reversed.toList());
}
