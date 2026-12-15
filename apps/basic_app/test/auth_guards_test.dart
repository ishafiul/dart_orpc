import 'package:basic_app/environment/app_env.dart';
import 'package:basic_app/guard/jwt_auth_guard.dart';
import 'package:basic_app/guard/permission_guard.dart';
import 'package:basic_app/modules/auth/auth_user.dart';
import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:dart_orpc/dart_orpc.dart';
import 'package:test/test.dart';

final _env = AppEnv.fromMap({
  'JWT_SECRET': 'guard-secret-of-at-least-32-bytes',
});

const _readTodos = ProcedureMetadata(
  rpcMethod: 'todo.list',
  controllerNamespace: 'todo',
  methodName: 'list',
  outputTypeCode: 'TodoListResponseDto',
  customMetadata: [
    ProcedureCustomMetadata(
      key: 'permissions',
      value: {
        'anyOf': ['todo.read', 'todo.admin'],
      },
    ),
  ],
);

String _token(Map<String, Object?> claims) => JWT(
  claims,
  issuer: _env.jwtIssuer,
).sign(SecretKey(_env.jwtSecret), expiresIn: _env.jwtLifetime);

RpcContext _context({String? token}) => RpcContext(
  headers: {if (token != null) 'authorization': 'Bearer $token'},
  bindings: const RpcContextBindings.empty().withValue(appEnvKey, _env),
);

Future<RpcContext> _guard(List<RpcGuard> guards, {String? token}) =>
    runRpcGuards(
      guards,
      rpcContext: _context(token: token),
      procedure: _readTodos,
    );

Matcher _throwsRpc(RpcErrorCode code) => throwsA(
  isA<RpcException>().having((error) => error.code, 'code', code),
);

void main() {
  group('Given the permission guard alone', () {
    test('When no earlier guard bound a user Then it refuses the call', () {
      expect(
        _guard([TodoPermissionGuard()]),
        _throwsRpc(RpcErrorCode.unauthorized),
      );
    });
  });

  group('Given the JWT guard', () {
    test('When the token is valid Then it binds the user it names', () async {
      final guarded = await _guard(
        [BasicAppJwtAuthGuard()],
        token: _token({
          'sub': '7',
          'email': 'ada@example.com',
          'name': 'Ada',
          permissionsClaim: ['todo.read'],
        }),
      );

      final user = guarded.requireBinding(authUserKey);
      expect(user.id, '7');
      expect(user.email, 'ada@example.com');
      expect(user.name, 'Ada');
      expect(user.grantedPermissions, {'todo.read'});
    });

    test(
      'When the token has no permissions claim Then it grants none',
      () async {
        final guarded = await _guard(
          [BasicAppJwtAuthGuard()],
          token: _token({'sub': '7'}),
        );

        expect(guarded.requireBinding(authUserKey).grantedPermissions, isEmpty);
      },
    );

    for (final (name, claims) in <(String, Map<String, Object?>)>[
      ('no subject', {permissionsClaim: <String>[]}),
      (
        'permissions that are not a list',
        {'sub': '7', permissionsClaim: 'todo.read'},
      ),
      (
        'a permission that is not a string',
        {
          'sub': '7',
          permissionsClaim: ['todo.read', 1],
        },
      ),
      ('an email that is not a string', {'sub': '7', 'email': 1}),
    ]) {
      test('When the token has $name Then it refuses the call', () {
        expect(
          _guard([BasicAppJwtAuthGuard()], token: _token(claims)),
          _throwsRpc(RpcErrorCode.unauthorized),
        );
      });
    }
  });

  group('Given the JWT guard before the permission guard', () {
    final guards = [BasicAppJwtAuthGuard(), TodoPermissionGuard()];

    test('When the user has a required permission Then the call passes', () {
      expect(
        _guard(
          guards,
          token: _token({
            'sub': '7',
            permissionsClaim: ['todo.admin'],
          }),
        ),
        completes,
      );
    });

    test(
      'When the user lacks every required permission Then it is forbidden',
      () {
        expect(
          _guard(
            guards,
            token: _token({
              'sub': '7',
              permissionsClaim: ['todo.write'],
            }),
          ),
          _throwsRpc(RpcErrorCode.forbidden),
        );
      },
    );

    test('When there is no token Then it is unauthorized', () {
      expect(_guard(guards), _throwsRpc(RpcErrorCode.unauthorized));
    });
  });
}
