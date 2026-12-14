import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:test/test.dart';

import 'support/generator_test_harness.dart';

void main() {
  group('Given a provider factory that returns a Future', () {
    late GeneratorBuilderRun run;

    setUpAll(() async {
      run = await runModuleBuilder(_asyncFactorySource);
    });

    test('When the builder runs Then the container awaits the factory', () {
      expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
      expect(
        run.compactOutput,
        contains(builtProvider('database', 'openDatabase()', isAsync: true)),
      );
    });

    test('When the builder runs Then a FutureOr factory is awaited too', () {
      expect(
        run.compactOutput,
        contains(builtProvider('cache', 'openCache(database)', isAsync: true)),
      );
    });

    test('When the builder runs Then dependents receive the awaited value', () {
      expect(
        run.compactOutput,
        contains(builtProvider('userService', 'UserService(database, cache)')),
      );
      expect(
        run.compactOutput,
        contains('final Database? database;'),
        reason: 'the override is typed by the provided type, not the Future',
      );
    });

    test('When the builder runs Then the output is valid Dart', () {
      expect(parseString(content: run.generatedOutput).errors, isEmpty);
    });
  });

  group('Given a provider factory whose Future resolves to another type', () {
    test('When the builder runs Then generation fails', () async {
      final run = await runModuleBuilder(_wrongAsyncFactorySource);

      expect(run.succeeded, isFalse);
      expect(
        run.errors.join('\n'),
        contains(
          'Provider factory "openDatabase" must return an instance '
          'assignable to "Database".',
        ),
      );
    });
  });

  group('Given a module with providers and a controller', () {
    late GeneratorBuilderRun run;

    setUpAll(() async {
      run = await runModuleBuilder(_controllerModuleSource);
    });

    test('When the builder runs Then it emits an overrides class with one '
        'nullable field per provider', () {
      expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
      final output = run.compactOutput;
      expect(output, contains('final class AppModuleOverrides {'));
      expect(
        output,
        contains(
          'const AppModuleOverrides({this.clock, this.greetingService});',
        ),
      );
      expect(output, contains('final Clock? clock;'));
      expect(output, contains('final GreetingService? greetingService;'));
    });

    test('When the builder runs Then controllers cannot be overridden', () {
      final overrides = RegExp(
        r'final class AppModuleOverrides \{.*?\n\}',
        dotAll: true,
      ).firstMatch(run.generatedOutput)![0]!;
      expect(overrides, isNot(contains('greetingController')));
      expect(
        run.compactOutput,
        contains(
          builtController(
            'greetingController',
            'GreetingController(greetingService)',
          ),
        ),
      );
    });

    test('When the builder runs Then every entry point accepts overrides', () {
      const parameter =
          'AppModuleOverrides overrides = const AppModuleOverrides()';
      final output = run.compactOutput;
      for (final signature in [
        r'Future<_$AppModuleContainer> _$createAppModuleContainer({',
        'Future<RpcProcedureRegistry> procedureRegistry({',
        'Future<RestRouteRegistry> restRouteRegistry({',
        'Future<RpcHttpApp> buildRpcApp({',
      ]) {
        expect(output, contains('$signature $parameter'), reason: signature);
      }
      expect(
        output,
        contains('dartOrpcBuildAppModuleRpcApp(overrides: overrides,'),
      );
    });

    test('When the builder runs Then the container scope owns the '
        'providers and disposes them', () {
      final output = run.compactOutput;
      expect(output, contains('RpcProviderScope.build((scope) async {'));
      expect(output, contains('Future<void> dispose() => _scope.dispose();'));
      expect(output, contains('onClose: container.dispose,'));
    });
  });

  group('Given a module without providers', () {
    test('When the builder runs Then it emits no overrides class', () async {
      final run = await runModuleBuilder(_controllerOnlyModuleSource);

      expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
      expect(run.generatedOutput, isNot(contains('Overrides')));
      expect(
        run.compactOutput,
        contains(
          r'Future<_$AppModuleContainer> _$createAppModuleContainer() =>',
        ),
      );
      expect(
        run.compactOutput,
        contains(builtController('statusController', 'StatusController()')),
      );
    });
  });
}

const _asyncFactorySource = r'''
library example;

import 'dart:async';

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';

part 'example.g.dart';

@Module(
  providers: [UserService],
  bindings: [
    RpcProviderBinding.useFactory(provide: Database, factory: openDatabase),
    RpcProviderBinding.useFactory(provide: Cache, factory: openCache),
  ],
)
final class AppModule {
  const AppModule();
}

final class Database {}

final class Cache {}

Future<Database> openDatabase() async => Database();

FutureOr<Cache> openCache(Database database) => Cache();

final class UserService {
  const UserService(this.database, this.cache);

  final Database database;
  final Cache cache;
}
''';

const _wrongAsyncFactorySource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';

part 'example.g.dart';

@Module(
  bindings: [
    RpcProviderBinding.useFactory(provide: Database, factory: openDatabase),
  ],
)
final class AppModule {
  const AppModule();
}

final class Database {}

Future<String> openDatabase() async => 'not a database';
''';

const _controllerModuleSource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';

part 'example.g.dart';

@Module(providers: [Clock, GreetingService], controllers: [GreetingController])
final class AppModule {
  const AppModule();
}

final class Clock {}

final class GreetingService {
  const GreetingService(this.clock);

  final Clock clock;
}

@Controller('greeting')
final class GreetingController {
  const GreetingController(this.greetingService);

  final GreetingService greetingService;

  @RpcMethod()
  String hello() => 'hello';
}
''';

const _controllerOnlyModuleSource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';

part 'example.g.dart';

@Module(controllers: [StatusController])
final class AppModule {
  const AppModule();
}

@Controller('status')
final class StatusController {
  @RpcMethod()
  String ping() => 'pong';
}
''';
