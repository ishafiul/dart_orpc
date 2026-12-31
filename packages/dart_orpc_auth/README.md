# dart_orpc_auth

[Documentation](https://shafi.dev/dart-orpc/packages/auth) · [dart_orpc](https://pub.dev/packages/dart_orpc) · [GitHub](https://github.com/ishafiul/dart_orpc)

JWT and API-key authentication guards and declarative permission checks for
dart_orpc servers. The guards verify a credential and bind a typed principal
for later guards and handlers; `PermissionGuard` enforces
`@RequirePermissions` against it, and `RateLimitGuard` enforces `@RateLimit`
on a procedure over every transport. Most
applications get them through the [`dart_orpc`](../dart_orpc) facade.

```dart
final class AppJwtGuard extends JwtAuthGuard<AuthUser> {
  AppJwtGuard(AppConfig config)
    : _verifier = JwtVerifier(
        keys: RemoteJwks(config.jwksUri),
        issuers: {config.issuer},
        audiences: {'shop-api'},
      );

  final JwtVerifier _verifier;

  @override
  JwtVerifier verifierFor(RpcContext context) => _verifier;

  @override
  RpcContextKey<AuthUser> get principalKey => authUserKey;

  @override
  AuthUser? principal(VerifiedJwt jwt, RpcContext context) =>
      switch (jwt.subject) {
        final id? => AuthUser(id: id),
        null => null,
      };
}
```

- HMAC, RSA (PKCS#1 v1.5 and PSS) and ECDSA signatures, each key bound to one
  algorithm.
- `exp`, `nbf`, `iss` and `aud` checks with clock-skew leeway.
- Key rotation by `kid`, from fixed keys or a cached remote JWKS.
- `JwtSigner.hmac` issues tokens for `JwtVerifier.hmac`, for an app with its
  own login.
- `ApiKeyAuthGuard` with constant-time, hash-only key lookup.
- A principal that is already bound, as by `app.invoke(bindings: ...)`, is
  kept, so procedures can be called in-process as a known caller.
- `requiresCredential => false` for optional authentication: anonymous calls
  continue without a principal, and a bad credential is still refused.
- `@RequirePermissions(anyOf: ..., allOf: ...)` on controllers and procedures,
  enforced by a `PermissionGuard<P>` that fails closed. The matching rule is
  the app's: override `hasPermission` for wildcards or implied permissions,
  or `allows` to decide a whole declaration.
- `MetadataPolicyGuard<P, R>` for your own declarative policy annotation
  (scopes, tenant roles, ...), with the same metadata reading and
  fail-closed behaviour.

See the [authentication guide](https://shafi.dev/dart-orpc/guides/auth-and-guards#built-in-jwt-and-api-key-guards).
