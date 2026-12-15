import 'package:basic_app/modules/auth/auth_user.dart';
import 'package:dart_orpc/dart_orpc.dart';

final class TodoPermissionGuard extends PermissionGuard<AuthUser> {
  @override
  RpcContextKey<AuthUser> get principalKey => authUserKey;

  @override
  Set<String> permissionsOf(AuthUser user, RpcContext context) =>
      user.grantedPermissions;
}
