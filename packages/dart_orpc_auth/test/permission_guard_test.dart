import 'package:dart_orpc_auth/dart_orpc_auth.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:test/test.dart';

final class _User {
  const _User(this.permissions);

  final Set<String> permissions;
}

const _userKey = RpcContextKey<_User>('test.user');

final class _PermissionGuard extends PermissionGuard<_User> {
  @override
  RpcContextKey<_User> get principalKey => _userKey;

  @override
  Future<Set<String>> permissionsOf(_User user, RpcContext context) async =>
      user.permissions;
}

ProcedureMetadata _procedure(List<JsonObject> requirements) =>
    ProcedureMetadata(
      rpcMethod: 'order.list',
      controllerNamespace: 'order',
      methodName: 'list',
      outputTypeCode: 'void',
      customMetadata: [
        for (final value in requirements)
          ProcedureCustomMetadata(
            key: requirePermissionsMetadataKey,
            value: value,
          ),
      ],
    );

Future<RpcContext> _run(
  List<JsonObject> requirements, {
  Set<String>? granted,
}) => runRpcGuards(
  [_PermissionGuard()],
  rpcContext: RpcContext(
    headers: const {},
    bindings: granted == null
        ? const RpcContextBindings.empty()
        : const RpcContextBindings.empty().withValue(_userKey, _User(granted)),
  ),
  procedure: _procedure(requirements),
);

/// `admin` grants everything; `order.*` grants every `order.` permission.
final class _WildcardGuard extends _PermissionGuard {
  @override
  bool hasPermission(Set<String> granted, String permission) =>
      granted.contains('admin') ||
      granted.contains(permission) ||
      granted.contains('${permission.split('.').first}.*');
}

final class _TenantUser extends _User {
  const _TenantUser(super.permissions, {required this.suspended});

  final bool suspended;
}

/// A suspended tenant's users keep their permissions but can't use them.
final class _TenantGuard extends _PermissionGuard {
  @override
  bool allows(
    _User principal,
    Set<String> granted,
    PermissionRequirement requirement,
    RpcGuardContext context,
  ) =>
      !(principal is _TenantUser && principal.suspended) &&
      requirement.isMetBy(granted);
}

final class _CountingGuard extends _PermissionGuard {
  int lookups = 0;

  @override
  Future<Set<String>> permissionsOf(_User user, RpcContext context) async {
    lookups++;
    return user.permissions;
  }
}

Future<RpcContext> _runWith(
  RpcGuard guard,
  List<JsonObject> requirements,
  _User user,
) => runRpcGuards(
  [guard],
  rpcContext: RpcContext(
    headers: const {},
    bindings: const RpcContextBindings.empty().withValue(_userKey, user),
  ),
  procedure: _procedure(requirements),
);

Matcher _throwsRpc(RpcErrorCode code) =>
    throwsA(isA<RpcException>().having((error) => error.code, 'code', code));

void main() {
  group('Given a procedure without permission declarations', () {
    test('When no principal is bound Then the call passes', () async {
      await expectLater(_run(const []), completes);
    });
  });

  group('Given a procedure that requires anyOf', () {
    const requirements = <JsonObject>[
      {
        'anyOf': ['order.read', 'order.admin'],
        'allOf': null,
      },
    ];

    test('When no principal is bound Then it is UNAUTHORIZED', () {
      expect(_run(requirements), _throwsRpc(RpcErrorCode.unauthorized));
    });

    test('When the principal has one of them Then the call passes', () async {
      await expectLater(
        _run(requirements, granted: {'order.admin'}),
        completes,
      );
    });

    test('When the principal has none of them Then it is FORBIDDEN', () {
      expect(
        _run(requirements, granted: {'cart.write'}),
        _throwsRpc(RpcErrorCode.forbidden),
      );
    });
  });

  group('Given a procedure that requires allOf', () {
    const requirements = <JsonObject>[
      {
        'allOf': ['order.read', 'order.write'],
      },
    ];

    test('When the principal has all of them Then the call passes', () async {
      await expectLater(
        _run(requirements, granted: {'order.read', 'order.write', 'x'}),
        completes,
      );
    });

    test('When the principal lacks one Then it is FORBIDDEN', () {
      expect(
        _run(requirements, granted: {'order.read'}),
        _throwsRpc(RpcErrorCode.forbidden),
      );
    });
  });

  group('Given controller and method declarations together', () {
    const requirements = <JsonObject>[
      {
        'anyOf': ['admin'],
      },
      {
        'allOf': ['order.write'],
      },
    ];

    test('When the principal meets only one Then it is FORBIDDEN', () {
      expect(
        _run(requirements, granted: {'admin'}),
        _throwsRpc(RpcErrorCode.forbidden),
      );
    });

    test('When the principal meets both Then the call passes', () async {
      await expectLater(
        _run(requirements, granted: {'admin', 'order.write'}),
        completes,
      );
    });
  });

  group('Given an empty anyOf', () {
    test('When any principal calls Then it is FORBIDDEN', () {
      expect(
        _run(
          const [
            {'anyOf': <Object?>[]},
          ],
          granted: {'admin'},
        ),
        _throwsRpc(RpcErrorCode.forbidden),
      );
    });
  });

  group('Given malformed permission metadata', () {
    for (final (label, metadata) in <(String, JsonObject)>[
      ('neither field', {'anyOf': null, 'allOf': null}),
      ('a string instead of a list', {'anyOf': 'admin'}),
      (
        'a blank permission',
        {
          'allOf': ['  '],
        },
      ),
    ]) {
      test('When it has $label Then it fails closed as INTERNAL_ERROR', () {
        expect(
          _run([metadata], granted: {'admin'}),
          throwsA(
            isA<RpcException>()
                .having((e) => e.code, 'code', RpcErrorCode.internalError)
                .having((e) => e.message, 'message', 'Internal server error.')
                .having((e) => e.diagnostic, 'diagnostic', isNotNull),
          ),
        );
      });
    }
  });

  group('Given RequirePermissions', () {
    test('When read back from metadata Then the requirement matches', () {
      final requirement = PermissionRequirement.fromMetadata(const {
        'anyOf': ['a', 'b'],
        'allOf': ['c'],
      });

      expect(requirement.anyOf, ['a', 'b']);
      expect(requirement.allOf, ['c']);
      expect(requirement.isMetBy({'b', 'c'}), isTrue);
      expect(requirement.isMetBy({'a'}), isFalse);
    });
  });

  group('Given a guard that matches wildcards', () {
    const requirements = <JsonObject>[
      {
        'allOf': ['order.read', 'order.cancel'],
      },
    ];

    test(
      'When the principal has order.* Then every order. permission holds',
      () async {
        await expectLater(
          _runWith(_WildcardGuard(), requirements, const _User({'order.*'})),
          completes,
        );
      },
    );

    test('When the principal has admin Then the call passes', () async {
      await expectLater(
        _runWith(_WildcardGuard(), requirements, const _User({'admin'})),
        completes,
      );
    });

    test(
      'When the principal has another area\'s wildcard Then it is FORBIDDEN',
      () {
        expect(
          _runWith(_WildcardGuard(), requirements, const _User({'cart.*'})),
          _throwsRpc(RpcErrorCode.forbidden),
        );
      },
    );
  });

  group('Given a guard that decides from the principal', () {
    const requirements = <JsonObject>[
      {
        'anyOf': ['order.read'],
      },
    ];

    test('When the tenant is active Then the permission counts', () async {
      await expectLater(
        _runWith(
          _TenantGuard(),
          requirements,
          const _TenantUser({'order.read'}, suspended: false),
        ),
        completes,
      );
    });

    test('When the tenant is suspended Then it is FORBIDDEN', () {
      expect(
        _runWith(
          _TenantGuard(),
          requirements,
          const _TenantUser({'order.read'}, suspended: true),
        ),
        _throwsRpc(RpcErrorCode.forbidden),
      );
    });
  });

  group('Given several declarations on one procedure', () {
    test('When the call is checked Then permissions are loaded once', () async {
      final guard = _CountingGuard();

      await _runWith(guard, const [
        {
          'anyOf': ['a'],
        },
        {
          'allOf': ['b'],
        },
      ], const _User({'a', 'b'}));

      expect(guard.lookups, 1);
    });
  });

  group('Given a requirement and a custom membership test', () {
    test(
      'When isSatisfiedBy is used Then the test decides each permission',
      () {
        const requirement = PermissionRequirement(
          anyOf: ['x.read'],
          allOf: ['y.write'],
        );

        expect(
          requirement.isSatisfiedBy(
            (p) => p.startsWith('x.') || p == 'y.write',
          ),
          isTrue,
        );
        expect(requirement.isSatisfiedBy((p) => p.startsWith('x.')), isFalse);
      },
    );
  });
}
