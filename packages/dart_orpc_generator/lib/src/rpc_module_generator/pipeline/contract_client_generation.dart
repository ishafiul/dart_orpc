part of '../../rpc_module_generator.dart';

/// The modules that get a client library in the generated contract package.
final class ContractModuleSet {
  const ContractModuleSet._(this._moduleTypeKeys, this.libraries);

  final Set<String> _moduleTypeKeys;

  /// Server libraries that declare at least one of the modules.
  final Set<AssetId> libraries;

  bool _contains(InterfaceElement module) =>
      _moduleTypeKeys.contains(_typeKeyFor(module.thisType));
}

/// Whether [library] declares a class annotated with `@Module`.
bool declaresRpcModule(LibraryElement library) =>
    LibraryReader(library).classes.any(_moduleChecker.hasAnnotationOfExact);

/// Resolves the root module in [rootLibrary] and every module it imports that
/// exposes RPC procedures, directly or through its own imports.
///
/// Modules without procedures, such as infrastructure modules, get no client
/// library, and modules the root does not reach are left out.
Future<ContractModuleSet> resolveContractModules(
  BuildStep buildStep,
  AssetId rootLibrary,
) async {
  if (!await buildStep.resolver.isLibrary(rootLibrary)) {
    throw InvalidGenerationSourceError(
      'dart_orpc_contract: root_module "${rootLibrary.path}" is not a Dart '
      'library of package "${rootLibrary.package}".',
    );
  }
  final library = await buildStep.resolver.libraryFor(rootLibrary);
  final roots = LibraryReader(library).classes
      .where(_moduleChecker.hasAnnotationOfExact)
      .toList(growable: false);
  if (roots.isEmpty) {
    throw InvalidGenerationSourceError(
      'dart_orpc_contract: root_module "${rootLibrary.path}" declares no '
      '@Module class.',
    );
  }

  final typeKeys = <String>{};
  final libraries = <AssetId>{};
  for (final root in roots) {
    final plan = const _ModuleAnalyzer().analyze(
      root,
      annotation: _readModuleAnnotation(root),
    );
    for (final module in [
      plan.rootModule,
      ...plan.rootModule.allImportedModules.where(
        (module) => module.rpcCompatibleControllers.isNotEmpty,
      ),
    ]) {
      typeKeys.add(module.typeKey);
      libraries.add(
        await buildStep.resolver.assetIdForElement(module.moduleElement),
      );
    }
  }
  return ContractModuleSet._(typeKeys, libraries);
}

/// Generates the client library for the modules of [modules] declared in the
/// library [buildStep] is building.
///
/// The library imports only `package:dart_orpc_contract`, the copied DTO
/// libraries, and the client libraries of imported modules. A procedure type
/// declared anywhere else fails generation.
Future<String> generateContractClientLibrary(
  BuildStep buildStep, {
  required ContractPackageOptions options,
  required ContractModuleSet modules,
}) async {
  final library = await buildStep.inputLibrary;
  final plans = [
    for (final module in LibraryReader(library).classes)
      if (_moduleChecker.hasAnnotationOfExact(module) &&
          modules._contains(module))
        const _ModuleAnalyzer().analyze(
          module,
          annotation: _readModuleAnnotation(module),
        ),
  ];

  final imports = <String>{
    "import 'package:dart_orpc_contract/dart_orpc_contract.dart';",
  };
  final exports = <String>{};
  for (final plan in plans) {
    final directives = await _contractClientDirectives(
      plan,
      buildStep: buildStep,
      options: options,
    );
    imports.addAll(directives.imports);
    exports.addAll(directives.exports);
  }

  return _emitContractClientLibrary(
    source: buildStep.inputId.uri.toString(),
    imports: imports,
    exports: exports,
    plans: plans,
  );
}

Future<({Set<String> imports, Set<String> exports})> _contractClientDirectives(
  _ModuleGenerationPlan plan, {
  required BuildStep buildStep,
  required ContractPackageOptions options,
}) async {
  final rootPackage = buildStep.inputId.package;
  final current = buildStep.inputId;
  final imports = <String>{};
  final exports = <String>{};

  for (final module in plan.importedModulesWithRpcClients) {
    final asset = await buildStep.resolver.assetIdForElement(
      module.moduleElement,
    );
    if (asset == current) {
      continue;
    }
    final uri = options.contractUriFor(
      ContractPackageOptions.clientPathFor(asset.path),
    );
    imports.add("import '$uri';");
    exports.add("export '$uri';");
  }

  for (final controller in plan.rpcClientControllers) {
    for (final procedure in controller.rpcCompatibleProcedures) {
      for (final element in [
        procedure.inputTypeElement,
        procedure.outputTypeElement,
      ]) {
        final uri = await _contractUriForType(
          element,
          procedure: procedure,
          buildStep: buildStep,
          rootPackage: rootPackage,
          options: options,
        );
        if (uri != null) {
          imports.add("import '$uri';");
          exports.add("export '$uri';");
        }
      }
    }
  }
  return (imports: imports, exports: exports);
}

/// The contract package URI that declares [element], or `null` when the
/// contract facade or the SDK already provides it.
Future<String?> _contractUriForType(
  Element? element, {
  required _ResolvedProcedure procedure,
  required BuildStep buildStep,
  required String rootPackage,
  required ContractPackageOptions options,
}) async {
  final library = element?.library;
  if (element == null || library == null || library.isInSdk) {
    return null;
  }
  final asset = await buildStep.resolver.assetIdForElement(element);
  if (asset.package == rootPackage) {
    if (options.isDtoLibrary(asset.path)) {
      return options.contractUriFor(asset.path);
    }
    throw InvalidGenerationSourceError(
      'Procedure "${procedure.rpcMethod}" uses "${element.displayName}" from '
      '${asset.uri}, which is not a DTO library. The contract package '
      '"${options.packageName}" copies only DTO libraries '
      '(${options.dtoFiles.pattern}); move "${element.displayName}" into one.',
      element: element,
    );
  }
  if (browserSafeRuntimePackages.contains(asset.package)) {
    return null;
  }
  throw InvalidGenerationSourceError(
    'Procedure "${procedure.rpcMethod}" uses "${element.displayName}" from '
    '${asset.uri}. The contract package "${options.packageName}" supports '
    'procedure types from the DTO libraries of package "$rootPackage" and '
    'from dart_orpc only.',
    element: element,
  );
}
