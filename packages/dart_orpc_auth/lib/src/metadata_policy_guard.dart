import 'dart:async';

import 'package:dart_orpc_core/dart_orpc_core.dart';

/// A guard that enforces a declarative access policy: annotations recorded
/// as procedure metadata under [metadataKey], checked against the principal
/// an authentication guard bound.
///
/// It does the parts every such guard needs and is easy to get wrong:
/// reading the declarations of the controller and the procedure, failing
/// closed, and reporting errors consistently. Subclasses say what a
/// declaration means:
///
/// ```dart
/// @RpcMetadata('scopes')
/// final class RequireScope {
///   const RequireScope(this.scope);
///   final String scope;
/// }
///
/// final class ScopeGuard extends MetadataPolicyGuard<AuthUser, String> {
///   @override
///   RpcContextKey<AuthUser> get principalKey => authUserKey;
///
///   @override
///   String get metadataKey => 'scopes';
///
///   @override
///   String parse(JsonObject metadata) => switch (metadata['scope']) {
///     final String scope when scope.isNotEmpty => scope,
///     _ => throw ArgumentError.value(metadata, 'metadata', 'needs "scope"'),
///   };
///
///   @override
///   bool check(AuthUser user, String scope, RpcGuardContext context) =>
///       user.scopes.contains(scope);
/// }
/// ```
///
/// A procedure without declarations passes. With declarations, every one
/// must hold: no bound principal is `UNAUTHORIZED`, a declaration that
/// [check] rejects is [deny] (`FORBIDDEN` by default), and a declaration
/// that [parse] rejects is `INTERNAL_ERROR`, since it is a bug in the app,
/// not in the call. List the guard after the authentication guard.
abstract base class MetadataPolicyGuard<P extends Object, R>
    implements RpcGuard {
  const MetadataPolicyGuard();

  /// The key the authentication guard binds the principal under.
  RpcContextKey<P> get principalKey;

  /// The procedure metadata key the policy's annotation is recorded under:
  /// the name given to its `@RpcMetadata`.
  String get metadataKey;

  /// Reads one declaration recorded under [metadataKey].
  ///
  /// Throw an [ArgumentError] or a [FormatException] when [metadata] does
  /// not have the expected shape; the call then fails with
  /// `INTERNAL_ERROR`, and the reason goes to the server's diagnostics only.
  R parse(JsonObject metadata);

  /// Whether [principal] meets [requirement].
  FutureOr<bool> check(P principal, R requirement, RpcGuardContext context);

  /// Checks every declaration that applies to the call, in order, and
  /// throws [deny] for the first one [principal] does not meet.
  ///
  /// Override it to share work between declarations, such as loading the
  /// principal's grants once; keep failing closed.
  FutureOr<void> enforce(
    P principal,
    List<R> requirements,
    RpcGuardContext context,
  ) async {
    for (final requirement in requirements) {
      if (!await check(principal, requirement, context)) {
        throw deny(requirement, context);
      }
    }
  }

  /// The error for a [requirement] the principal does not meet.
  ///
  /// Clients see its message, so keep it free of policy details they
  /// shouldn't learn.
  RpcException deny(R requirement, RpcGuardContext context) =>
      RpcException.forbidden('Access denied.');

  @override
  Future<void> canActivate(RpcGuardContext context) async {
    final requirements = <R>[];
    for (final metadata in context.procedure.metadataValues(metadataKey)) {
      try {
        requirements.add(parse(metadata));
      } on Object catch (error) {
        if (error is! ArgumentError && error is! FormatException) rethrow;
        throw RpcException(
          code: RpcErrorCode.internalError,
          message: 'Internal server error.',
          diagnostic:
              'Invalid "$metadataKey" metadata on '
              '"${context.procedure.rpcMethod}": ${_reason(error)}',
        );
      }
    }
    if (requirements.isEmpty) return;
    final principal = context.rpcContext.binding(principalKey);
    if (principal == null) {
      throw RpcException.unauthorized('Authentication is required.');
    }
    await enforce(principal, List.unmodifiable(requirements), context);
  }
}

Object? _reason(Object error) => switch (error) {
  ArgumentError(:final message) => message,
  FormatException(:final message) => message,
  _ => error,
};
