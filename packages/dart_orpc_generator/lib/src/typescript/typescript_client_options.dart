import 'package:build/build.dart';

/// Options of the `dart_orpc_generator:dart_orpc_typescript` builder.
///
/// The builder is off until a target sets `root_module`. When it is on, it
/// writes one TypeScript file, [output], with a client for every procedure
/// that module reaches:
///
/// ```yaml
/// targets:
///   $default:
///     builders:
///       dart_orpc_generator:dart_orpc_typescript:
///         options:
///           root_module: lib/app.dart
/// ```
final class TypeScriptClientOptions {
  const TypeScriptClientOptions._({
    required this.rootModule,
    required this.output,
  });

  /// Reads the builder options, or returns `null` when the builder is off.
  static TypeScriptClientOptions? fromBuilderOptions(BuilderOptions options) {
    final config = options.config;
    final rootModule = config['root_module'];
    if (rootModule == null) return null;
    if (rootModule is! String ||
        !rootModule.startsWith('lib/') ||
        !rootModule.endsWith('.dart')) {
      throw ArgumentError.value(
        rootModule,
        'root_module',
        'dart_orpc_typescript needs the library of the root @Module, '
            'such as lib/app.dart',
      );
    }
    final output = config['output'] ?? defaultOutput;
    if (output is! String ||
        !output.endsWith('.ts') ||
        output.startsWith('/') ||
        output.contains(r'\') ||
        output.split('/').any((part) => part.isEmpty || part.startsWith('.'))) {
      throw ArgumentError.value(
        output,
        'output',
        'dart_orpc_typescript needs the path of a .ts file inside the '
            'package, such as $defaultOutput',
      );
    }
    return TypeScriptClientOptions._(rootModule: rootModule, output: output);
  }

  /// The file written when `output` is not set.
  static const defaultOutput = 'typescript/client.ts';

  /// Path of the library that declares the root `@Module`.
  final String rootModule;

  /// Path of the generated file, relative to the package.
  final String output;
}
