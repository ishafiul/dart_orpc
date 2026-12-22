part of '../../rpc_module_generator.dart';

/// Generates the TypeScript client of the `@Module` that [rootLibrary]
/// declares and of every module it imports.
Future<String> generateTypeScriptClient(
  BuildStep buildStep,
  AssetId rootLibrary,
) async {
  if (!await buildStep.resolver.isLibrary(rootLibrary)) {
    throw InvalidGenerationSourceError(
      'dart_orpc_typescript: root_module "${rootLibrary.path}" is not a Dart '
      'library of package "${rootLibrary.package}".',
    );
  }
  final library = await buildStep.resolver.libraryFor(rootLibrary);
  final roots = LibraryReader(library).classes
      .where(_moduleChecker.hasAnnotationOfExact)
      .toList(growable: false);
  if (roots.length != 1) {
    throw InvalidGenerationSourceError(
      'dart_orpc_typescript: root_module "${rootLibrary.path}" must declare '
      'one @Module class, but declares ${roots.length}.',
    );
  }
  return _emitTypeScriptClient(
    source: rootLibrary.uri.toString(),
    context: const _ModuleAnalyzer().analyze(
      roots.single,
      annotation: _readModuleAnnotation(roots.single),
    ),
  );
}
