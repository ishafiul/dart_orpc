import 'dart:io';

import 'package:basic_app/app.orpc.dart';
import 'package:basic_app/database/app_database.dart';
import 'package:basic_app/environment/app_env.dart';
import 'package:dart_orpc/dart_orpc.dart';
import 'package:test/test.dart';

const _createTodo = 'todo.create';

void main() {
  late RpcHttpApp app;

  setUp(() async {
    final directory = Directory.systemTemp.createTempSync('basic-app-meta');
    addTearDown(() => directory.deleteSync(recursive: true));
    final database = AppDatabase.atPath('${directory.path}/todos.db');
    addTearDown(database.close);
    app = await const AppModule().buildRpcApp(
      overrides: AppModuleOverrides(appDatabase: database),
      bindings: const RpcContextBindings.empty().withValue(
        appEnvKey,
        AppEnv.fromMap({'JWT_SECRET': 'metadata-secret-of-at-least-32-bytes'}),
      ),
    );
    addTearDown(app.close);
  });

  test(
    'Given a generated app When its metadata is read Then it lists the '
    'procedures and DTO schemas the app serves',
    () {
      final metadata = app.appMetadata!;

      expect(metadata.procedures.methods, contains(_createTodo));
      expect(
        metadata.procedures.methods,
        unorderedEquals(app.procedures.methods),
      );
      expect(metadata.dtoSchemas['CreateTodoDto'], isNotNull);
    },
  );

  test(
    'Given a generated app When a procedure is described as an LLM tool '
    'Then its parameters come from the DTO schema without references',
    () {
      final metadata = app.appMetadata!;
      final procedure = metadata.procedures[_createTodo]!;

      final parameters = JsonSchemaGenerator(
        metadata.dtoSchemas,
        style: JsonSchemaStyle.inline,
      ).procedureInput(procedure)!;

      expect(procedure.description, isNotEmpty);
      expect(parameters['type'], 'object');
      expect(parameters['properties'], contains('title'));
      expect(parameters.toString(), isNot(contains(r'$ref')));
    },
  );
}
