import 'package:basic_app/modules/auth/auth_user.dart';
import 'package:basic_app/utils/require_permissions.dart';
import 'package:dart_orpc/dart_orpc.dart';

const _notAuthenticated = 'Authentication is required.';
const _missingPermission = 'Missing required permission.';

final class TodoPermissionGuard implements RpcGuard {
  @override
  void canActivate(RpcGuardContext context) {
    final rules = [
      for (final metadata in context.procedure.metadataValues(
        permissionMetadataKey,
      ))
        PermissionRule.fromMetadata(
          metadata,
          procedure: context.procedure.rpcMethod,
        ),
    ];
    if (rules.isEmpty) {
      return;
    }
    final user = context.rpcContext.binding(authUserKey);
    if (user == null) {
      throw RpcException.unauthorized(_notAuthenticated);
    }
    final granted = user.grantedPermissions;
    for (final rule in rules) {
      final anyOf = rule.anyOf;
      if (anyOf != null && anyOf.isNotEmpty && !anyOf.any(granted.contains)) {
        throw RpcException.forbidden(_missingPermission);
      }
      final allOf = rule.allOf;
      if (allOf != null && !granted.containsAll(allOf)) {
        throw RpcException.forbidden(_missingPermission);
      }
    }
  }
}
