import 'dart:async';

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';

/// The procedure metadata key [RequirePermissions] is recorded under.
const requirePermissionsMetadataKey = 'permissions';

const _anyOfField = 'anyOf';
const _allOfField = 'allOf';

/// Declares the permissions a caller needs, checked by a [PermissionGuard].
///
/// Put it on a controller to cover all of its procedures, or on a procedure;
/// every declaration that applies must hold:
///
/// ```dart
/// @RequirePermissions(anyOf: ['order.read', 'order.admin'])
/// @RpcMethod(name: 'list')
/// Future<OrderPageDto> list(RpcContext context) => ...;
/// ```
///
/// [anyOf] holds when the caller has at least one of its permissions, and
/// [allOf] when the caller has every one; when both are given, both must
/// hold. The declaration is recorded as procedure metadata, so it grants or
/// denies nothing without a [PermissionGuard] on the procedure.
@RpcMetadata(requirePermissionsMetadataKey)
final class RequirePermissions {
  const RequirePermissions({this.anyOf, this.allOf})
    : assert(
        anyOf != null || allOf != null,
        'RequirePermissions needs anyOf, allOf or both.',
      );

  final List<String>? anyOf;
  final List<String>? allOf;
}

/// One [RequirePermissions] declaration, read back from procedure metadata.
final class PermissionRequirement {
  const PermissionRequirement({this.anyOf, this.allOf});

  /// Reads a declaration recorded under [requirePermissionsMetadataKey].
  ///
  /// Throws an [ArgumentError] when [metadata] is not a list of non-empty
  /// strings under `anyOf` or `allOf`, or names neither.
  factory PermissionRequirement.fromMetadata(JsonObject metadata) {
    final anyOf = _permissions(metadata, _anyOfField);
    final allOf = _permissions(metadata, _allOfField);
    if (anyOf == null && allOf == null) {
      throw ArgumentError.value(
        metadata,
        'metadata',
        'Permission metadata needs "$_anyOfField", "$_allOfField" or both.',
      );
    }
    return PermissionRequirement(anyOf: anyOf, allOf: allOf);
  }

  final List<String>? anyOf;
  final List<String>? allOf;

  /// Whether a caller with the [granted] permissions meets this requirement.
  ///
  /// An empty [anyOf] can't be met, so a declaration never opens access by
  /// mistake.
  bool isMetBy(Set<String> granted) {
    final anyOf = this.anyOf;
    if (anyOf != null && !anyOf.any(granted.contains)) return false;
    final allOf = this.allOf;
    if (allOf != null && !granted.containsAll(allOf)) return false;
    return true;
  }
}

List<String>? _permissions(JsonObject metadata, String field) {
  final value = metadata[field];
  if (value == null) return null;
  if (value is! List<Object?> ||
      value.any((item) => item is! String || item.trim().isEmpty)) {
    throw ArgumentError.value(
      metadata,
      'metadata',
      'Permission metadata "$field" must be a list of non-empty strings.',
    );
  }
  return List.unmodifiable(value.cast<String>());
}

/// A guard that enforces the [RequirePermissions] declarations of a
/// procedure against the principal an authentication guard bound.
///
/// Extend it, name the principal's key, and say which permissions the
/// principal has; where they come from (token claims, roles in a database)
/// is the app's choice:
///
/// ```dart
/// final class AppPermissionGuard extends PermissionGuard<AuthUser> {
///   @override
///   RpcContextKey<AuthUser> get principalKey => authUserKey;
///
///   @override
///   Set<String> permissionsOf(AuthUser user, RpcContext context) =>
///       user.permissions;
/// }
/// ```
///
/// List it after the authentication guard: `@UseGuards([AppJwtGuard,
/// AppPermissionGuard])`. A procedure without declarations passes. With
/// declarations, it fails closed: no bound principal is `UNAUTHORIZED`, a
/// requirement the principal doesn't meet is `FORBIDDEN`, and malformed
/// metadata is `INTERNAL_ERROR`.
abstract base class PermissionGuard<P extends Object> implements RpcGuard {
  const PermissionGuard();

  /// The key the authentication guard binds the principal under.
  RpcContextKey<P> get principalKey;

  /// The permissions [principal] has.
  FutureOr<Set<String>> permissionsOf(P principal, RpcContext context);

  @override
  Future<void> canActivate(RpcGuardContext context) async {
    final requirements = <PermissionRequirement>[];
    for (final metadata in context.procedure.metadataValues(
      requirePermissionsMetadataKey,
    )) {
      try {
        requirements.add(PermissionRequirement.fromMetadata(metadata));
      } on ArgumentError catch (error) {
        throw RpcException(
          code: RpcErrorCode.internalError,
          message: 'Internal server error.',
          diagnostic:
              'Invalid permission metadata on '
              '"${context.procedure.rpcMethod}": ${error.message}',
        );
      }
    }
    if (requirements.isEmpty) return;
    final principal = context.rpcContext.binding(principalKey);
    if (principal == null) {
      throw RpcException.unauthorized('Authentication is required.');
    }
    final granted = await permissionsOf(principal, context.rpcContext);
    for (final requirement in requirements) {
      if (!requirement.isMetBy(granted)) {
        throw RpcException.forbidden('Missing required permission.');
      }
    }
  }
}
