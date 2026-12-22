import 'package:test/test.dart';

import 'support/contract_package_harness.dart';

void main() {
  group('Given a server package with the contract builder on', () {
    late ContractBuilderRun run;

    setUpAll(() async {
      run = await runContractBuilder(_appSources);
    });

    test('When it builds Then it writes the contract package files', () {
      expect(run.errors, isEmpty);
      expect(run.contractFiles, [
        'contract/analysis_options.yaml',
        'contract/lib/a_contract.dart',
        'contract/lib/app.client.dart',
        'contract/lib/feature/feature_dtos.dart',
        'contract/lib/feature/feature_dtos.g.dart',
        'contract/lib/feature/feature_module.client.dart',
        'contract/pubspec.yaml',
      ]);
    });

    test('When it builds Then the module client matches the golden', () async {
      await expectGolden(
        run.read('contract/lib/feature/feature_module.client.dart'),
        'feature_module.client.dart.golden',
      );
    });

    test('When it builds Then the root client matches the golden', () async {
      await expectGolden(
        run.read('contract/lib/app.client.dart'),
        'app.client.dart.golden',
      );
    });

    test(
      'When it builds Then client libraries import only the contract facade, '
      'copied DTOs and other client libraries',
      () {
        for (final path in [
          'contract/lib/app.client.dart',
          'contract/lib/feature/feature_module.client.dart',
        ]) {
          final uris = _directiveUris(run.read(path));
          expect(uris, isNotEmpty, reason: path);
          for (final uri in uris) {
            expect(
              uri == 'package:dart_orpc_contract/dart_orpc_contract.dart' ||
                  uri.startsWith('package:a_contract/') &&
                      (uri.endsWith('_dtos.dart') ||
                          uri.endsWith('.client.dart')),
              isTrue,
              reason: '$path must not reference $uri',
            );
          }
        }
      },
    );

    test(
      'When it builds Then DTO libraries and their parts are copied',
      () async {
        await expectGolden(
          run.read('contract/lib/feature/feature_dtos.dart'),
          'feature_dtos.dart.golden',
        );
        expect(
          run.read('contract/lib/feature/feature_dtos.g.dart'),
          allOf(
            startsWith('// GENERATED CODE - DO NOT MODIFY BY HAND\n'),
            contains("part of 'feature_dtos.dart';"),
            contains('const featureDtoVersion = 1;'),
          ),
        );
      },
    );

    test(
      'When it builds Then the pubspec and barrel match the goldens',
      () async {
        await expectGolden(
          run.read('contract/pubspec.yaml'),
          'pubspec.yaml.golden',
        );
        await expectGolden(
          run.read('contract/lib/a_contract.dart'),
          'barrel.golden',
        );
        expect(
          run.read('contract/analysis_options.yaml'),
          contains('analyzer:'),
        );
      },
    );

    test('When a module is not reachable from the root or has no procedures '
        'Then it gets no client library', () {
      expect(
        run.contractFiles,
        isNot(
          anyOf(
            contains('contract/lib/unused/unused_module.client.dart'),
            contains('contract/lib/infra/infra_module.client.dart'),
          ),
        ),
      );
    });

    test('When it builds Then server libraries are never copied', () {
      expect(
        run.contractFiles.where(
          (path) =>
              path.contains('controller') ||
              path.contains('service') ||
              path.endsWith('feature_module.dart'),
        ),
        isEmpty,
      );
    });
  });

  group('Given the contract builder options', () {
    test('When package_name is not set Then nothing is written', () async {
      final run = await runContractBuilder(_appSources, options: const {});

      expect(run.succeeded, isTrue);
      expect(run.contractFiles, isEmpty);
    });

    test('When workspace is set Then the pubspec uses the workspace', () async {
      final run = await runContractBuilder(
        _appSources,
        options: {
          ...contractOptions,
          'workspace': true,
          'description': "Feature API's contract.",
          'dependencies': {'meta': '^1.17.0'},
        },
      );

      final pubspec = run.read('contract/pubspec.yaml');
      expect(pubspec, contains('resolution: workspace'));
      expect(pubspec, contains("description: 'Feature API''s contract.'"));
      expect(pubspec, contains('meta: ^1.17.0'));
    });

    for (final (name, options, message) in [
      (
        'package_name is not a package name',
        {...contractOptions, 'package_name': 'Bad-Name'},
        'package_name',
      ),
      ('root_module is missing', {'package_name': 'a_contract'}, 'root_module'),
      (
        'dto_files is outside lib/',
        {...contractOptions, 'dto_files': 'bin/**.dart'},
        'dto_files',
      ),
      (
        'workspace is not a bool',
        {...contractOptions, 'workspace': 'yes'},
        'workspace',
      ),
      (
        'description is not text',
        {...contractOptions, 'description': 1},
        'description',
      ),
      (
        'dependencies is not a map of constraints',
        {
          ...contractOptions,
          'dependencies': {'meta': 1},
        },
        'dependencies',
      ),
    ]) {
      test('When $name Then the builder fails with the option name', () {
        expect(
          () => runContractBuilder(_appSources, options: options),
          throwsA(
            isA<ArgumentError>().having((error) => error.name, 'name', message),
          ),
        );
      });
    }

    test('When dto_files is set Then those libraries are the DTOs', () async {
      final sources = {
        for (final entry in _appSources.entries)
          entry.key
              .replaceFirst('feature_dtos.dart', 'feature_contract.dart')
              .replaceFirst(
                'feature_dtos.g.dart',
                'feature_contract.g.dart',
              ): entry.value
              .replaceAll('feature_dtos.dart', 'feature_contract.dart')
              .replaceAll('feature_dtos.g.dart', 'feature_contract.g.dart'),
      };
      final run = await runContractBuilder(
        sources,
        options: {...contractOptions, 'dto_files': 'lib/**_contract.dart'},
      );

      expect(run.errors, isEmpty);
      expect(
        run.contractFiles,
        containsAll([
          'contract/lib/feature/feature_contract.dart',
          'contract/lib/feature/feature_contract.g.dart',
        ]),
      );
    });

    test('When root_module does not exist Then generation fails', () async {
      final run = await runContractBuilder(
        _appSources,
        options: {...contractOptions, 'root_module': 'lib/missing.dart'},
      );

      expect(run.succeeded, isFalse);
      expect(run.errors.join('\n'), contains('lib/missing.dart'));
    });

    test('When root_module declares no module Then generation fails', () async {
      final run = await runContractBuilder(
        _appSources,
        options: {
          ...contractOptions,
          'root_module': 'lib/feature/feature_service.dart',
        },
      );

      expect(run.succeeded, isFalse);
      expect(run.errors.join('\n'), contains('declares no @Module'));
    });
  });

  group('Given the output option', () {
    test('When it is set Then the same package is written there', () async {
      final byDefault = await runContractBuilder(_appSources);
      final run = await runContractBuilder(
        _appSources,
        options: {...contractOptions, 'output': 'clients/dart'},
      );

      expect(run.errors, isEmpty);
      expect(run.contractFiles, isEmpty);
      expect(run.outputs, [
        for (final path in byDefault.contractFiles)
          path.replaceFirst('contract/', 'clients/dart/'),
      ]);
      for (final path in byDefault.contractFiles) {
        expect(
          run.read(path.replaceFirst('contract/', 'clients/dart/')),
          byDefault.read(path),
        );
      }
    });

    for (final output in [
      '',
      '.',
      '../client',
      '/client',
      'client/',
      r'clients\dart',
      'lib/client',
      'build',
      1,
    ]) {
      test('When it is "$output" Then the options are rejected', () {
        expect(
          () => runContractBuilder(
            _appSources,
            options: {...contractOptions, 'output': output},
          ),
          throwsA(isA<ArgumentError>().having((e) => e.name, 'name', 'output')),
        );
      });
    }
  });

  group('Given a contract that would not be browser-safe', () {
    test('When a procedure type is declared outside a DTO library '
        'Then generation fails and names the type', () async {
      final run = await runContractBuilder({
        ..._appSources,
        'lib/feature/feature_controller.dart': _controllerSource
            .replaceFirst(
              "import 'feature_service.dart';",
              "import 'feature_service.dart';\nimport 'feature_model.dart';",
            )
            .replaceFirst(
              "@RpcMethod(name: 'count')\n  int count() => 1;",
              "@RpcMethod(name: 'model')\n  FeatureModel model() => const FeatureModel(name: 'x');",
            ),
        'lib/feature/feature_model.dart': _featureModelSource,
      });

      expect(run.succeeded, isFalse);
      expect(
        run.errors.join('\n'),
        allOf(contains('FeatureModel'), contains('not a DTO library')),
      );
    });

    test('When a DTO library imports a server library '
        'Then generation fails with the import chain', () async {
      final run = await runContractBuilder({
        ..._appSources,
        'lib/feature/feature_dtos.dart': _dtoSource.replaceFirst(
          "part 'feature_dtos.g.dart';",
          "import 'feature_service.dart';\n\npart 'feature_dtos.g.dart';",
        ),
      });

      expect(run.succeeded, isFalse);
      expect(
        run.errors.join('\n'),
        allOf(
          contains('package:a/feature/feature_dtos.dart'),
          contains('package:a/feature/feature_service.dart'),
          contains('server code is not part of the contract'),
        ),
      );
    });

    test('When a DTO library reaches dart:io through a package '
        'Then generation fails with the import chain', () async {
      final run = await runContractBuilder(
        {
          ..._appSources,
          'lib/feature/feature_dtos.dart': _dtoSource.replaceFirst(
            "part 'feature_dtos.g.dart';",
            "import 'package:b/b.dart';\n\npart 'feature_dtos.g.dart';",
          ),
        },
        otherPackages: {
          'b|lib/b.dart': "export 'src/files.dart';\n",
          'b|lib/src/files.dart': "import 'dart:io';\n\nFile? file;\n",
        },
      );

      expect(run.succeeded, isFalse);
      expect(
        run.errors.join('\n'),
        allOf(
          contains('package:b/b.dart'),
          contains('package:b/src/files.dart'),
          contains('dart:io is not available in browsers'),
        ),
      );
    });

    test('When a package picks dart:io only through a conditional import '
        'Then the browser branch is checked and generation succeeds', () async {
      final run = await runContractBuilder(
        {
          ..._appSources,
          'lib/feature/feature_dtos.dart': _dtoSource.replaceFirst(
            "part 'feature_dtos.g.dart';",
            "import 'package:b/b.dart';\n\npart 'feature_dtos.g.dart';",
          ),
        },
        otherPackages: {
          'b|lib/b.dart':
              "import 'src/stub.dart' if (dart.library.io) 'src/io.dart' "
              "if (dart.library.js_interop) 'src/web.dart';\n"
              "export 'src/stub.dart' if (dart.library.io) 'src/io.dart';\n",
          'b|lib/src/stub.dart': 'const platform = 0;\n',
          'b|lib/src/web.dart': 'const platform = 1;\n',
          'b|lib/src/io.dart': "import 'dart:io';\n\nconst platform = 2;\n",
          'b|pubspec.yaml': 'name: b\nversion: 1.2.0\n',
        },
      );

      expect(run.errors, isEmpty);
      expect(run.read('contract/pubspec.yaml'), contains('  b: ^1.2.0'));
    });

    test('When a DTO library imports a server facade library other than '
        'dart_orpc.dart Then generation fails', () async {
      final run = await runContractBuilder({
        ..._appSources,
        'lib/feature/feature_dtos.dart': _dtoSource.replaceFirst(
          "part 'feature_dtos.g.dart';",
          "import 'package:dart_orpc/testing.dart';\n\n"
              "part 'feature_dtos.g.dart';",
        ),
      });

      expect(run.succeeded, isFalse);
      expect(
        run.errors.join('\n'),
        contains('package:dart_orpc includes the HTTP server'),
      );
    });

    test('When a DTO uses a server-only symbol from package:dart_orpc '
        'Then generation fails and names the symbol', () async {
      final run = await runContractBuilder({
        ..._appSources,
        'lib/feature/feature_dtos.dart': _dtoSource.replaceFirst(
          'final class FeatureDto {',
          'const serverOptions = RpcHttpServerOptions();\n\n'
              'final class FeatureDto {',
        ),
      });

      expect(run.succeeded, isFalse);
      expect(
        run.errors.join('\n'),
        allOf(contains('RpcHttpServerOptions'), contains('only a server')),
      );
    });

    test('When a DTO library imports a package without a known version '
        'Then generation fails and asks for the constraint', () async {
      final run = await runContractBuilder(
        {
          ..._appSources,
          'lib/feature/feature_dtos.dart': _dtoSource.replaceFirst(
            "part 'feature_dtos.g.dart';",
            "import 'package:c/c.dart';\n\npart 'feature_dtos.g.dart';",
          ),
        },
        otherPackages: {'c|lib/c.dart': 'const c = 0;\n'},
      );

      expect(run.succeeded, isFalse);
      expect(
        run.errors.join('\n'),
        allOf(contains('package "c"'), contains('version constraint')),
      );
    });
  });
}

List<String> _directiveUris(String source) => [
  for (final match in RegExp(
    r"^(?:import|export) '([^']+)'",
    multiLine: true,
  ).allMatches(source))
    match.group(1)!,
];

const _appSource = '''
import 'package:dart_orpc/dart_orpc.dart';

import 'feature/feature_module.dart';
import 'infra/infra_module.dart';

@Module(imports: [InfraModule, FeatureModule])
final class AppModule {
  const AppModule();
}
''';

const _infraModuleSource = '''
import 'package:dart_orpc/dart_orpc.dart';

final class Clock {
  const Clock();
}

@Module(providers: [Clock], exports: [Clock])
final class InfraModule {
  const InfraModule();
}
''';

const _featureModuleSource = '''
import 'package:dart_orpc/dart_orpc.dart';

import 'feature_controller.dart';
import 'feature_service.dart';

@Module(controllers: [FeatureController], providers: [FeatureService])
final class FeatureModule {
  const FeatureModule();
}
''';

const _serviceSource = '''
import 'dart:io';

import 'feature_dtos.dart';

final class FeatureService {
  FeatureDto get(GetFeatureDto input) =>
      FeatureDto(id: input.id, name: Platform.localHostname);
}
''';

const _controllerSource = '''
import 'package:dart_orpc/dart_orpc.dart';

import 'feature_dtos.dart';
import 'feature_service.dart';

@Controller('feature')
final class FeatureController {
  FeatureController(this.service);

  final FeatureService service;

  @RpcMethod(name: 'get', path: RestMapping.get('/features/:id'))
  Future<FeatureDto> get(RpcContext _, @RpcInput() GetFeatureDto input) async =>
      service.get(input);

  @RpcMethod(name: 'watch')
  Stream<FeatureDto> watch(RpcContext _, @RpcInput() GetFeatureDto input) =>
      Stream.value(service.get(input));

  @RpcMethod(name: 'count')
  int count() => 1;

  @RpcMethod(name: 'reset')
  Future<void> reset() async {}
}
''';

const _dtoSource = '''
import 'package:dart_orpc/dart_orpc.dart';
import 'package:meta/meta.dart';

part 'feature_dtos.g.dart';

@immutable
final class GetFeatureDto {
  const GetFeatureDto({required this.id});

  factory GetFeatureDto.fromJson(Object? json) {
    final object = expectJsonObject(json, context: 'GetFeatureDto');
    return GetFeatureDto(id: expectStringField(object, 'id', nonEmpty: true));
  }

  final String id;

  JsonObject toJson() => {'id': id};
}

final class FeatureDto {
  const FeatureDto({required this.id, required this.name});

  factory FeatureDto.fromJson(Object? json) {
    final object = expectJsonObject(json, context: 'FeatureDto');
    return FeatureDto(
      id: expectStringField(object, 'id', nonEmpty: true),
      name: expectStringField(object, 'name', nonEmpty: true),
    );
  }

  final String id;
  final String name;

  JsonObject toJson() => {'id': id, 'name': name};
}
''';

const _dtoPartSource = '''
// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'feature_dtos.dart';

const featureDtoVersion = 1;
''';

const _featureModelSource = '''
import 'package:dart_orpc/dart_orpc.dart';

final class FeatureModel {
  const FeatureModel({required this.name});

  factory FeatureModel.fromJson(Object? json) => FeatureModel(
    name: expectStringField(
      expectJsonObject(json, context: 'FeatureModel'),
      'name',
    ),
  );

  final String name;

  JsonObject toJson() => {'name': name};
}
''';

const _unusedModuleSource = '''
import 'package:dart_orpc/dart_orpc.dart';

@Controller('unused')
final class UnusedController {
  @RpcMethod(name: 'ping')
  String ping() => 'pong';
}

@Module(controllers: [UnusedController])
final class UnusedModule {
  const UnusedModule();
}
''';

const _appSources = {
  'lib/app.dart': _appSource,
  'lib/infra/infra_module.dart': _infraModuleSource,
  'lib/feature/feature_module.dart': _featureModuleSource,
  'lib/feature/feature_controller.dart': _controllerSource,
  'lib/feature/feature_service.dart': _serviceSource,
  'lib/feature/feature_dtos.dart': _dtoSource,
  'lib/feature/feature_dtos.g.dart': _dtoPartSource,
  'lib/unused/unused_module.dart': _unusedModuleSource,
};
