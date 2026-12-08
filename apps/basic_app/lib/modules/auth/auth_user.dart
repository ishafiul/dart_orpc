import 'package:dart_orpc/dart_orpc.dart';

final class AuthUser {
  const AuthUser({
    required this.id,
    required this.email,
    required this.name,
    required this.grantedPermissions,
  });

  final String id;
  final String? email;
  final String? name;
  final Set<String> grantedPermissions;
}

const authUserKey = RpcContextKey<AuthUser>('basic_app.authUser');

const permissionsClaim = 'permissions';

const newAccountPermissions = ['todo.read', 'todo.write', 'tenant.active'];
