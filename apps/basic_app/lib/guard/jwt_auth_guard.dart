import 'package:basic_app/environment/app_env.dart';
import 'package:basic_app/modules/auth/auth_user.dart';
import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:dart_orpc/dart_orpc.dart';

const _authorizationHeader = 'authorization';
const _bearerScheme = 'bearer';
const _whitespacePattern = r'\s+';
const _emailClaim = 'email';
const _nameClaim = 'name';
const _missingToken = 'Bearer token is required.';
const _wrongScheme = 'Authorization header must use Bearer scheme.';
const _invalidToken = 'Invalid or expired bearer token.';

final class BasicAppJwtAuthGuard implements RpcGuard {
  static final RegExp _whitespace = RegExp(_whitespacePattern);

  @override
  void canActivate(RpcGuardContext context) {
    final authorization = context.rpcContext.headerValue(_authorizationHeader);
    if (authorization == null) {
      throw RpcException.unauthorized(_missingToken);
    }

    final parts = authorization.trim().split(_whitespace);
    if (parts.length != 2 || parts.first.toLowerCase() != _bearerScheme) {
      throw RpcException.unauthorized(_wrongScheme);
    }

    final env = context.rpcContext.requireBinding(appEnvKey);
    final JWT jwt;
    try {
      jwt = JWT.verify(
        parts[1],
        SecretKey(env.jwtSecret),
        issuer: env.jwtIssuer,
      );
    } on JWTException {
      throw RpcException.unauthorized(_invalidToken);
    }
    context.bind(authUserKey, _authUser(jwt));
  }
}

AuthUser _authUser(JWT jwt) {
  if (jwt.payload case final Map<String, Object?> claims) {
    final claimed = (
      jwt.subject,
      claims[_emailClaim],
      claims[_nameClaim],
      claims[permissionsClaim] ?? const <Object?>[],
    );
    if (claimed
        case (
          final String id,
          final String? email,
          final String? name,
          final List<Object?> granted,
        )
        when id.isNotEmpty &&
            granted.every((permission) => permission is String)) {
      return AuthUser(
        id: id,
        email: email,
        name: name,
        grantedPermissions: {
          for (final permission in granted)
            if (permission case final String value) value,
        },
      );
    }
  }
  throw RpcException.unauthorized(_invalidToken);
}
