import 'dart:io';

import 'package:basic_app/app.orpc.dart';
import 'package:basic_app/database/app_database.dart';
import 'package:basic_app/environment/app_env.dart';
import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:dart_orpc/dart_orpc.dart';
import 'package:dart_orpc/testing.dart';
import 'package:test/test.dart';

void main() {
  late AppDatabase database;
  late RpcHttpApp app;
  late AppClient client;

  setUp(() async {
    final directory = Directory.systemTemp.createTempSync(
      'basic-app-lifecycle',
    );
    addTearDown(() => directory.deleteSync(recursive: true));
    database = AppDatabase.atPath('${directory.path}/todos.db');
    addTearDown(database.close);
    final env = AppEnv.fromMap({
      'JWT_SECRET': 'lifecycle-secret-of-at-least-32-bytes',
    });
    final token = JWT(
      {
        'sub': 'test-user',
        'permissions': ['todo.read', 'todo.write', 'tenant.active'],
      },
      issuer: env.jwtIssuer,
    ).sign(SecretKey(env.jwtSecret), expiresIn: env.jwtLifetime);

    app = await const AppModule().buildRpcApp(
      overrides: AppModuleOverrides(appDatabase: database),
      bindings: const RpcContextBindings.empty().withValue(appEnvKey, env),
    );
    addTearDown(app.close);
    client = const AppModule().createClient(
      transports: RpcClientTransports.duplex(
        InMemoryRpcTransport(app, headers: {'authorization': 'Bearer $token'}),
      ),
    );
  });

  test('Given a database override When the app handles calls Then every module uses it', () async {
    final created = await client.todo.create(
      const CreateTodoDto(title: 'Overridden'),
    );

    final rows = await database.select(database.todos).get();

    expect(rows.map((row) => row.id), [created.id]);
  });

  test('Given a database override When the app closes Then the override stays open for its owner', () async {
    await app.close();

    await expectLater(
      database.select(database.todos).get(),
      completion(isEmpty),
    );
  });
}
