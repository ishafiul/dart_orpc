import 'dart:async';

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';

import 'metadata_policy_guard.dart';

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
  bool isMetBy(Set<String> granted) => isSatisfiedBy(granted.contains);

  /// Whether a caller for whom [has] holds of a permission meets this
  /// requirement: at least one [anyOf] and every [allOf].
  ///
  /// Use it when holding a permission is more than set membership, such as
  /// wildcards or permissions that imply others.
  bool isSatisfiedBy(bool Function(String permission) has) {
    final anyOf = this.anyOf;
    if (anyOf != null && !anyOf.any(has)) return false;
    final allOf = this.allOf;
    if (allOf != null && !allOf.every(has)) return false;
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
/// How a requirement is matched is the app's choice too. By default a
/// permission is held when it is in the granted set, and a declaration holds
/// with one of its `anyOf` and all of its `allOf`. Override [hasPermission]
/// for wildcards or permissions that imply others, or [allows] to decide a
/// whole declaration, for example from the principal's tenant. For a policy
/// that isn't about permission names, extend [MetadataPolicyGuard] with
/// your own annotation instead.
///
/// List it after the authentication guard: `@UseGuards([AppJwtGuard,
/// AppPermissionGuard])`. A procedure without declarations passes. With
/// declarations, it fails closed: no bound principal is `UNAUTHORIZED`, a
/// requirement the principal doesn't meet is `FORBIDDEN`, and malformed
/// metadata is `INTERNAL_ERROR`. [permissionsOf] is called once per call,
/// however many declarations apply.
abstract base class PermissionGuard<P extends Object>
    extends MetadataPolicyGuard<P, PermissionRequirement> {
  const PermissionGuard();

  /// The permissions [principal] has.
  FutureOr<Set<String>> permissionsOf(P principal, RpcContext context);

  /// Whether the [granted] permissions include [permission].
  ///
  /// Exact membership by default. Override it to give `order.*` every
  /// `order.` permission, or to let `order.manage` imply `order.read`.
  bool hasPermission(Set<String> granted, String permission) =>
      granted.contains(permission);

  /// Whether [principal], with the [granted] permissions, meets
  /// [requirement].
  ///
  /// By default: one of its `anyOf` and all of its `allOf`, by
  /// [hasPermission].
  FutureOr<bool> allows(
    P principal,
    Set<String> granted,
    PermissionRequirement requirement,
    RpcGuardContext context,
  ) => requirement.isSatisfiedBy(
    (permission) => hasPermission(granted, permission),
  );

  @override
  String get metadataKey => requirePermissionsMetadataKey;

  @override
  PermissionRequirement parse(JsonObject metadata) =>
      PermissionRequirement.fromMetadata(metadata);

  @override
  Future<bool> check(
    P principal,
    PermissionRequirement requirement,
    RpcGuardContext context,
  ) async => allows(
    principal,
    await permissionsOf(principal, context.rpcContext),
    requirement,
    context,
  );

  @override
  Future<void> enforce(
    P principal,
    List<PermissionRequirement> requirements,
    RpcGuardContext context,
  ) async {
    final granted = await permissionsOf(principal, context.rpcContext);
    for (final requirement in requirements) {
      if (!await allows(principal, granted, requirement, context)) {
        throw deny(requirement, context);
      }
    }
  }

  @override
  RpcException deny(
    PermissionRequirement requirement,
    RpcGuardContext context,
  ) => RpcException.forbidden('Missing required permission.');
}
