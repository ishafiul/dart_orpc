import 'package:basic_app/modules/auth/auth_user.dart';
import 'package:dart_orpc/dart_orpc.dart';

const todoPermissionPrefix = 'todo.';
const todoAdminPermission = 'todo.admin';

final class TodoPermissionGuard extends PermissionGuard<AuthUser> {
  @override
  RpcContextKey<AuthUser> get principalKey => authUserKey;

  @override
  Set<String> permissionsOf(AuthUser user, RpcContext context) =>
      user.grantedPermissions;

  @override
  bool hasPermission(Set<String> granted, String permission) =>
      granted.contains(permission) || _todoAdminImplies(granted, permission);

  bool _todoAdminImplies(Set<String> granted, String permission) =>
      permission.startsWith(todoPermissionPrefix) &&
      granted.contains(todoAdminPermission);
}
