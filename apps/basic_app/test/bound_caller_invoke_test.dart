import 'dart:io';

import 'package:basic_app/app.orpc.dart';
import 'package:basic_app/database/app_database.dart';
import 'package:basic_app/environment/app_env.dart';
import 'package:basic_app/modules/auth/auth_user.dart';
import 'package:dart_orpc/dart_orpc.dart';
import 'package:test/test.dart';

const _reader = AuthUser(
  id: 'agent-user',
  email: null,
  name: null,
  grantedPermissions: {'todo.read'},
);

const _admin = AuthUser(
  id: 'admin-user',
  email: null,
  name: null,
  grantedPermissions: {'todo.admin'},
);

RpcContextBindings _caller(AuthUser user) =>
    const RpcContextBindings.empty().withValue(authUserKey, user);

Matcher _throwsRpc(RpcErrorCode code) => throwsA(
  isA<RpcException>().having((error) => error.code, 'code', code),
);

void main() {
  late RpcHttpApp app;

  setUp(() async {
    final directory = Directory.systemTemp.createTempSync('basic-app-invoke');
    addTearDown(() => directory.deleteSync(recursive: true));
    final database = AppDatabase.atPath('${directory.path}/todos.db');
    addTearDown(database.close);
    final env = AppEnv.fromMap({
      'JWT_SECRET': 'invoke-secret-of-at-least-32-bytes',
    });
    app = await const AppModule().buildRpcApp(
      overrides: AppModuleOverrides(appDatabase: database),
      bindings: const RpcContextBindings.empty().withValue(appEnvKey, env),
    );
    addTearDown(app.close);
  });

  test(
    'Given a bound caller When a JWT-guarded procedure is invoked in-process '
    'Then it runs as that caller without a token',
    () async {
      final output = await app.invoke('todo.list', bindings: _caller(_reader));

      expect(output, {'items': <Object?>[]});
    },
  );

  test(
    'Given a bound caller without the permission When a write is invoked '
    'Then the permission guard refuses it',
    () {
      expect(
        app.invoke(
          'todo.update',
          input: {'id': 1, 'title': 'x'},
          bindings: _caller(_reader),
        ),
        _throwsRpc(RpcErrorCode.forbidden),
      );
    },
  );

  test(
    'Given a caller with only todo.admin When a write is invoked '
    'Then the implied todo.write passes the guard and the handler reports '
    'the missing todo',
    () {
      expect(
        app.invoke(
          'todo.update',
          input: {'id': 1, 'title': 'x'},
          bindings: _caller(_admin),
        ),
        _throwsRpc(RpcErrorCode.notFound),
      );
    },
  );

  test(
    'Given no bound caller and no token When a procedure is invoked '
    'Then it is unauthorized',
    () {
      expect(app.invoke('todo.list'), _throwsRpc(RpcErrorCode.unauthorized));
    },
  );
}
