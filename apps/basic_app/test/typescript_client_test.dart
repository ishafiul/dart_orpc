import 'dart:io';

import 'package:basic_app/database/app_database.dart';
import 'package:basic_app/environment/app_env.dart';
import 'package:basic_app/modules/todo/todo_module.orpc.dart';
import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:dart_orpc/dart_orpc.dart';
import 'package:test/test.dart';

const _secret = 'typescript-secret-of-at-least-32-bytes!';

void main() {
  test(
    'Given the generated TypeScript client When Node runs it against the '
    'server Then calls, errors, files and streams work',
    () async {
      final directory = Directory.systemTemp.createTempSync('basic-app-ts');
      addTearDown(() => directory.deleteSync(recursive: true));
      final database = AppDatabase.atPath('${directory.path}/todos.db');
      addTearDown(database.close);
      final env = AppEnv.fromMap({'JWT_SECRET': _secret});
      final token = JWT(
        {
          'sub': 'typescript-user',
          'permissions': ['todo.read', 'todo.write', 'tenant.active'],
        },
        issuer: env.jwtIssuer,
      ).sign(SecretKey(env.jwtSecret), expiresIn: env.jwtLifetime);
      final app = await const TodoModule().buildRpcApp(
        appDatabase: database,
        bindings: const RpcContextBindings.empty().withValue(appEnvKey, env),
      );
      addTearDown(app.close);
      final server = await app.listen(
        0,
        hostname: InternetAddress.loopbackIPv4.address,
      );
      addTearDown(() => server.close(force: true));

      final result = await Process.run('node', [
        'test/typescript_client/client.ts',
        'http://${server.address.address}:${server.port}',
        token,
      ]).timeout(const Duration(seconds: 30));

      expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
      expect(result.stdout, contains('typescript client ok'));
    },
    skip: !File('typescript/client.ts').existsSync()
        ? 'the client is not generated: run build_runner build'
        : !_nodeRunsTypeScript()
        ? 'needs a Node that runs TypeScript files (22.18 or newer)'
        : false,
  );
}

bool _nodeRunsTypeScript() {
  try {
    final result = Process.runSync('node', [
      '-p',
      'Boolean(process.features.typescript)',
    ]);
    return result.exitCode == 0 && '${result.stdout}'.trim() == 'true';
  } on ProcessException {
    return false;
  }
}
