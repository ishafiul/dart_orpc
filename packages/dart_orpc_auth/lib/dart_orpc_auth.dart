/// JWT and API-key authentication guards and permission checks for
/// dart_orpc servers.
///
/// Extend [JwtAuthGuard] or [ApiKeyAuthGuard] to authenticate calls and
/// bind a typed principal for later guards and handlers, and
/// [PermissionGuard] to enforce [RequirePermissions] declarations, or
/// [MetadataPolicyGuard] to enforce an annotation of your own.
/// [RateLimitGuard] enforces [RateLimit] declarations. [JwtSigner]
/// issues tokens for an app with its own login.
library dart_orpc_auth;

export 'src/api_key_auth_guard.dart';
export 'src/credential_source.dart';
export 'src/jwt/jwt_algorithm.dart';
export 'src/jwt/jwt_key.dart';
export 'src/jwt/jwt_keys.dart';
export 'src/jwt/jwt_signer.dart';
export 'src/jwt/jwt_verifier.dart';
export 'src/jwt_auth_guard.dart';
export 'src/metadata_policy_guard.dart';
export 'src/permissions.dart';
export 'src/rate_limit.dart';
