import 'package:build/build.dart';
import 'package:glob/glob.dart';

import '../client_output_path.dart';

/// Options of the `dart_orpc_generator:dart_orpc_contract` builder.
///
/// The builder is off until a target sets `package_name`. When it is on, it
/// writes a client package into the server package, at `output`
/// ([defaultOutput] when it is not set):
///
/// ```yaml
/// targets:
///   $default:
///     builders:
///       dart_orpc_generator:dart_orpc_contract:
///         options:
///           package_name: my_app_contract
///           root_module: lib/app.dart
///           output: clients/dart
/// ```
final class ContractPackageOptions {
  ContractPackageOptions._({
    required this.packageName,
    required this.rootModule,
    required this.dtoFiles,
    required this.output,
    required this.workspace,
    required this.description,
    required this.dependencyOverrides,
  });

  /// Reads the builder options, or returns `null` when the builder is off.
  static ContractPackageOptions? fromBuilderOptions(BuilderOptions options) {
    final config = options.config;
    final packageName = config['package_name'];
    if (packageName == null) {
      return null;
    }
    if (packageName is! String || !_packageNamePattern.hasMatch(packageName)) {
      throw ArgumentError.value(
        packageName,
        'package_name',
        'dart_orpc_contract needs a valid Dart package name',
      );
    }

    final rootModule = config['root_module'];
    if (rootModule is! String ||
        !rootModule.startsWith('lib/') ||
        !rootModule.endsWith('.dart')) {
      throw ArgumentError.value(
        rootModule,
        'root_module',
        'dart_orpc_contract needs the library of the root @Module, '
            'such as lib/app.dart',
      );
    }

    final dtoFiles = config['dto_files'] ?? defaultDtoFiles;
    if (dtoFiles is! String || !dtoFiles.startsWith('lib/')) {
      throw ArgumentError.value(
        dtoFiles,
        'dto_files',
        'dart_orpc_contract needs a glob under lib/',
      );
    }

    final output = config['output'] ?? defaultOutput;
    if (output is! String ||
        !isClientOutputPath(output) ||
        _reservedDirectories.contains(output.split('/').first)) {
      throw ArgumentError.value(
        output,
        'output',
        'dart_orpc_contract needs a directory inside the package and outside '
            'lib/ and build/, such as $defaultOutput',
      );
    }

    final workspace = config['workspace'] ?? false;
    if (workspace is! bool) {
      throw ArgumentError.value(
        workspace,
        'workspace',
        'must be true or false',
      );
    }

    final description = config['description'];
    if (description != null && description is! String) {
      throw ArgumentError.value(description, 'description', 'must be text');
    }

    final dependencies = config['dependencies'] ?? const <String, Object?>{};
    if (dependencies is! Map ||
        dependencies.entries.any(
          (entry) => entry.key is! String || entry.value is! String,
        )) {
      throw ArgumentError.value(
        dependencies,
        'dependencies',
        'must map package names to version constraints',
      );
    }

    return ContractPackageOptions._(
      packageName: packageName,
      rootModule: rootModule,
      dtoFiles: Glob(dtoFiles),
      output: output,
      workspace: workspace,
      description: description as String?,
      dependencyOverrides: {
        for (final entry in dependencies.entries)
          entry.key as String: entry.value as String,
      },
    );
  }

  /// Glob of the DTO libraries when `dto_files` is not set.
  static const defaultDtoFiles = 'lib/**_dtos.dart';

  /// The generated package's directory when `output` is not set.
  static const defaultOutput = 'contract';

  /// `lib/` holds the server's own libraries, and `build/` is build_runner's.
  static const _reservedDirectories = {'lib', 'build'};

  static final _packageNamePattern = RegExp(r'^[a-z][a-z0-9_]*$');

  /// Name of the generated package.
  final String packageName;

  /// Path of the library that declares the root `@Module`.
  final String rootModule;

  /// Libraries copied into the generated package as DTOs.
  final Glob dtoFiles;

  /// Directory of the generated package, relative to the server package.
  final String output;

  /// Whether the generated pubspec uses `resolution: workspace`.
  final bool workspace;

  /// Description of the generated package.
  final String? description;

  /// Version constraints that replace the ones read from pubspec files.
  final Map<String, String> dependencyOverrides;

  /// Whether [path] is a DTO library.
  bool isDtoLibrary(String path) => dtoFiles.matches(path);

  /// The generated package's path for the server package's [path] under
  /// `lib/`.
  String outputPathFor(String path) => '$output/$path';

  /// The generated package's `package:` URI for the server's [path].
  String contractUriFor(String path) {
    assert(path.startsWith('lib/'), path);
    return 'package:$packageName/${path.substring(4)}';
  }

  /// Path of a module library's generated client library.
  static String clientPathFor(String path) =>
      '${path.substring(0, path.length - '.dart'.length)}.client.dart';
}
