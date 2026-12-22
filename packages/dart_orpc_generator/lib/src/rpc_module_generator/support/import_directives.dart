part of '../../rpc_module_generator.dart';

Future<Set<String>> _collectImportDirectivesForModule(
  _ResolvedModule rootModule, {
  required BuildStep buildStep,
  required List<_ResolvedInstantiation> importedProviderInstantiations,
  required List<_ExternalProviderRequirement> externalProviderRequirements,
  Iterable<Element> dtoElements = const [],
}) async {
  final currentLibraryAsset = buildStep.inputId;
  final imports = <String>{};
  final publicLibraries = _PublicLibraries.of(
    rootModule,
    currentPackage: currentLibraryAsset.package,
  );

  Future<void> addElementImport(Element? element, {String? usedIn}) async {
    if (element == null) {
      return;
    }
    final library = element.library;
    if (library == null || library.isInSdk || _isFrameworkCore(library)) {
      return;
    }
    if (publicLibraries.find(element, usedIn: usedIn)
        case (:final uri, :final names)?) {
      imports.add("import '$uri' show ${names.join(', ')};");
      return;
    }
    final asset = await buildStep.resolver.assetIdForElement(element);
    if (asset != currentLibraryAsset) {
      imports.add("import '${_packageImportUriFor(asset)}';");
    }
  }

  // Every module in the graph, not only direct imports: the DTO schema
  // registry composes each module's local registry.
  for (final importedModule in rootModule.allImportedModules) {
    final moduleAsset = await buildStep.resolver.assetIdForElement(
      importedModule.moduleElement,
    );
    if (moduleAsset != currentLibraryAsset) {
      imports.add(
        "import '${_packageImportUriFor(_orpcAssetFor(moduleAsset))}';",
      );
    }
  }

  for (final instantiation in [
    ...importedProviderInstantiations,
    ...rootModule.providerInstantiations,
  ]) {
    final usedIn =
        '${instantiation.typeName} ${instantiation.creationExpression}';
    await addElementImport(instantiation.providerElement, usedIn: usedIn);
    await addElementImport(instantiation.tokenElement, usedIn: usedIn);
  }
  for (final requirement in externalProviderRequirements) {
    await addElementImport(
      requirement.typeElement,
      usedIn: requirement.typeName,
    );
  }

  for (final controller in rootModule.allControllers) {
    await addElementImport(
      controller.controllerElement,
      usedIn: controller.typeName,
    );
  }

  for (final controller in rootModule.controllerBindings) {
    for (final procedure in controller.procedures) {
      await addElementImport(procedure.inputTypeElement);
      await addElementImport(procedure.outputTypeElement);
      for (final parameter in procedure.restInvocationParameters) {
        await addElementImport(parameter.typeElement);
      }
    }
  }
  for (final element in dtoElements) {
    await addElementImport(element);
  }

  return imports;
}

Future<Set<String>> _collectExportDirectivesForModule(
  _ResolvedModule rootModule, {
  required BuildStep buildStep,
}) async {
  final currentLibraryAsset = buildStep.inputId;
  final exports = <String>{};
  final publicLibraries = _PublicLibraries.of(
    rootModule,
    currentPackage: currentLibraryAsset.package,
  );

  Future<void> addElementExport(Element? element) async {
    if (element == null) {
      return;
    }
    final library = element.library;
    if (library == null || library.isInSdk || _isFrameworkCore(library)) {
      return;
    }
    if (publicLibraries.find(element) case (:final uri, :final names)?) {
      exports.add("export '$uri' show ${names.join(', ')};");
      return;
    }
    final asset = await buildStep.resolver.assetIdForElement(element);
    if (asset != currentLibraryAsset) {
      exports.add("export '${_packageImportUriFor(asset)}';");
    }
  }

  for (final importedModule in rootModule.importedModules) {
    if (importedModule.rpcCompatibleControllers.isEmpty) {
      continue;
    }
    final moduleAsset = await buildStep.resolver.assetIdForElement(
      importedModule.moduleElement,
    );
    if (moduleAsset != currentLibraryAsset) {
      exports.add(
        "export '${_packageImportUriFor(_orpcAssetFor(moduleAsset))}';",
      );
    }
  }

  for (final controller in rootModule.controllerBindings) {
    for (final procedure in controller.rpcCompatibleProcedures) {
      await addElementExport(procedure.inputTypeElement);
      await addElementExport(procedure.outputTypeElement);
    }
  }

  return exports;
}

AssetId _orpcAssetFor(AssetId asset) => asset.changeExtension('.orpc.dart');

String _packageImportUriFor(AssetId asset) {
  if (!asset.path.startsWith('lib/')) {
    throw ArgumentError.value(
      asset,
      'asset',
      'dart_orpc module generation only supports libraries under lib/.',
    );
  }
  return 'package:${asset.package}/${asset.path.substring(4)}';
}

/// Whether [library] belongs to dart_orpc_core, whose types, such as
/// `CursorPage`, generated libraries get through their `dart_orpc` import
/// rather than through the core package's `src/` libraries.
bool _isFrameworkCore(LibraryElement library) =>
    library.uri.scheme == 'package' &&
    library.uri.pathSegments.firstOrNull == 'dart_orpc_core';
