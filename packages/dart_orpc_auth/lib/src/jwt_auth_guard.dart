import 'dart:async';

import 'package:dart_orpc_core/dart_orpc_core.dart';

import 'credential_source.dart';
import 'jwt/jwt_keys.dart';
import 'jwt/jwt_verifier.dart';

/// A guard that authenticates calls with a JSON Web Token and binds the
/// caller as a typed principal [P] under [principalKey].
///
/// Extend it, give it a [JwtVerifier], and map the verified token to your
/// principal; the guard is constructed by dependency injection like any
/// other provider:
///
/// ```dart
/// final class AppJwtGuard extends JwtAuthGuard<AuthUser> {
///   AppJwtGuard(AppConfig config)
///     : _verifier = JwtVerifier(keys: RemoteJwks(config.jwksUri));
///
///   final JwtVerifier _verifier;
///
///   @override
///   JwtVerifier verifierFor(RpcContext context) => _verifier;
///
///   @override
///   RpcContextKey<AuthUser> get principalKey => authUserKey;
///
///   @override
///   AuthUser? principal(VerifiedJwt jwt, RpcContext context) =>
///       switch (jwt.subject) {
///         final id? => AuthUser(id: id),
///         null => null,
///       };
/// }
/// ```
///
/// A missing or rejected token, or a `null` principal, fails the call with
/// `UNAUTHORIZED`. Clients get one generic message; the reason, such as a
/// [JwtVerificationException], is the exception's server-only `diagnostic`.
/// Pair it with `@BearerAuth(guard: ...)` to document the scheme in OpenAPI.
///
/// When a principal is already bound under [principalKey], the guard keeps
/// it and reads no token: a call made in-process with `app.invoke(bindings:
/// ...)`, or by an endpoint that authenticated the caller another way, runs
/// as that caller. See [acceptsBoundPrincipal].
///
/// To let anonymous calls through as well, see [requiresCredential].
abstract base class JwtAuthGuard<P extends Object> implements RpcGuard {
  const JwtAuthGuard();

  /// The verifier for [context]'s token: usually one held by the guard, or
  /// one per tenant. Return the same instance for the same configuration,
  /// so a [RemoteJwks] keeps its cache.
  JwtVerifier verifierFor(RpcContext context);

  /// The key the principal is bound under, for later guards and handlers.
  RpcContextKey<P> get principalKey;

  /// Where the token is read from: an `Authorization: Bearer` header by
  /// default.
  RpcCredentialSource get tokenSource => const BearerTokenSource();

  /// The principal [jwt] stands for, or `null` to refuse the call, such as
  /// for a subject that no longer exists.
  FutureOr<P?> principal(VerifiedJwt jwt, RpcContext context);

  /// Whether a principal already bound under [principalKey] stands for the
  /// caller, so no token is read; `true` by default.
  ///
  /// Only server code binds values: app bindings, HTTP middleware, earlier
  /// guards and in-process callers. Return `false` to always require a token.
  bool get acceptsBoundPrincipal => true;

  /// Whether a call without a token is refused; `true` by default.
  ///
  /// Return `false` for a procedure that is public but does more for a known
  /// caller: a call without a token continues with no principal bound, and
  /// one with a rejected token still fails with `UNAUTHORIZED`. The handler
  /// reads the caller with `context.binding(principalKey)`, which is `null`
  /// for an anonymous call. Pair it with
  /// `@BearerAuth(guard: ..., required: false)`.
  bool get requiresCredential => true;

  @override
  Future<void> canActivate(RpcGuardContext context) async {
    if (acceptsBoundPrincipal &&
        context.rpcContext.binding(principalKey) != null) {
      return;
    }
    final token = tokenSource.read(context.rpcContext);
    if (token == null) {
      // A bound principal that this guard doesn't accept must not pass as the
      // caller, so only a call with none is anonymous.
      if (!requiresCredential &&
          context.rpcContext.binding(principalKey) == null) {
        return;
      }
      throw RpcException.unauthorized('A bearer token is required.');
    }
    final VerifiedJwt jwt;
    try {
      jwt = await verifierFor(context.rpcContext).verify(token);
    } on JwtVerificationException catch (error) {
      throw RpcException(
        code: RpcErrorCode.unauthorized,
        message: 'The bearer token is invalid or expired.',
        diagnostic: error,
      );
    }
    final principal = await this.principal(jwt, context.rpcContext);
    if (principal == null) {
      throw const RpcException(
        code: RpcErrorCode.unauthorized,
        message: 'The bearer token is invalid or expired.',
        diagnostic: 'The token has no principal.',
      );
    }
    context.bind(principalKey, principal);
  }
}
