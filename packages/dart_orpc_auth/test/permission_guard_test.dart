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
}
