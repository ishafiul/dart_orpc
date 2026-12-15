import 'dart:convert';

import 'package:basic_app/environment/app_env.dart';
import 'package:basic_app/modules/auth/auth_user.dart';
import 'package:dart_orpc/dart_orpc.dart';

const _emailClaim = 'email';
const _nameClaim = 'name';

final class BasicAppJwtAuthGuard extends JwtAuthGuard<AuthUser> {
  static final _verifiers = Expando<JwtVerifier>();

  @override
  RpcContextKey<AuthUser> get principalKey => authUserKey;

  @override
  JwtVerifier verifierFor(RpcContext context) {
    final env = context.env;
    return _verifiers[env] ??= JwtVerifier.hmac(
      utf8.encode(env.jwtSecret),
      issuers: {env.jwtIssuer},
    );
  }

  @override
  AuthUser? principal(VerifiedJwt jwt, RpcContext context) {
    final claimed = (
      jwt.subject,
      jwt.claims[_emailClaim],
      jwt.claims[_nameClaim],
      jwt.claims[permissionsClaim] ?? const <Object?>[],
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
    return null;
  }
}
