part of '../../rpc_module_generator.dart';

final class _ModuleAnalyzer {
  const _ModuleAnalyzer();

  _ModuleGenerationPlan analyze(
    InterfaceElement element, {
    required ConstantReader annotation,
  }) {
    final usedNames = <String>{};
    final moduleGraph = _resolveModuleGraph(
      element,
      annotation: annotation,
      usedNames: usedNames,
    );
    final rootModule = moduleGraph.rootModule;
    final allProviderInstantiations = [
      for (final module in moduleGraph.orderedModules)
        ...module.providerInstantiations,
    ];
    final allControllers = rootModule.allControllers;
    _validateUniqueProcedureContracts(rootModule, moduleElement: element);
    _validateUniqueProcedureErrors(rootModule, moduleElement: element);
    final importedModules = rootModule.importedModules;
    final importedModulesWithRpcClients = importedModules
        .where((module) => module.rpcCompatibleControllers.isNotEmpty)
        .toList(growable: false);
    final rpcClientControllers = rootModule.controllerBindings
        .where((controller) => controller.rpcCompatibleProcedures.isNotEmpty)
        .toList(growable: false);
    final composedRpcClientGetters = _resolveComposedRpcClientGetters(
      rootModule,
      moduleElement: element,
    );

    final openApiSchemaComponents = _collectOpenApiSchemaComponents(
      rootModule.controllerBindings,
    );
    final dtoSchemas = _extractModuleDtoSchemas(openApiSchemaComponents);
    final externalProviderRequirements = {
      for (final module in moduleGraph.orderedModules)
        for (final requirement in module.externalProviderRequirements)
          requirement.typeKey: requirement,
    }.values.toList(growable: false);
    return _ModuleGenerationPlan(
      moduleName: element.displayName,
      rootModule: rootModule,
      importedModulesWithRpcClients: importedModulesWithRpcClients,
      importedProviderInstantiations: allProviderInstantiations
          .where(
            (instantiation) =>
                !rootModule.providerInstantiations.contains(instantiation),
          )
          .toList(growable: false),
      rpcClientControllers: rpcClientControllers,
      hasLocalRpcClientControllers: rpcClientControllers.isNotEmpty,
      hasImportedRpcClientControllers: importedModulesWithRpcClients.isNotEmpty,
      needsTransportField: importedModulesWithRpcClients.isNotEmpty,
      composedRpcClientGetters: composedRpcClientGetters,
      generatedNames: _GeneratedModuleNames.forModule(
        element.displayName,
        // The root client is a public class of the generated library, which
        // apps import next to the libraries of the module's types. It must not
        // reuse a name the module works with: a `LlmModule` providing
        // `LlmClient` would otherwise generate a second `LlmClient`, and any
        // library importing both fails with an ambiguous import.
        reservedRootClientNames: {
          for (final getter in composedRpcClientGetters) getter.clientClassName,
          for (final instantiation in allProviderInstantiations)
            instantiation.typeName,
          for (final requirement in externalProviderRequirements)
            requirement.typeName,
          ..._topLevelNamesOf(element.library),
        },
      ),
      openApiTitle: _openApiTitleFor(element.displayName),
      openApiSchemaComponents: openApiSchemaComponents,
      dtoSchemas: dtoSchemas.schemas,
      dtoSchemaPackages: dtoSchemas.packages,
      unannotatedDtoSchemas: dtoSchemas.unannotated,
      metadataDtoValidation: _resolveMetadataDtoValidation(allControllers),
      containerMembers: [
        for (final instantiation in allProviderInstantiations)
          _GeneratedContainerMember(
            typeName: instantiation.typeName,
            name: instantiation.variableName,
          ),
        // Passed in rather than built, but procedures reach guards and
        // interceptors through the container, so one nothing in the graph
        // provides is kept here too.
        for (final requirement in externalProviderRequirements)
          _GeneratedContainerMember(
            typeName: requirement.typeName,
            name: requirement.variableName,
          ),
        for (final controller in allControllers)
          _GeneratedContainerMember(
            typeName: controller.typeName,
            name: controller.instanceName,
          ),
      ],
      externalProviderRequirements: externalProviderRequirements,
    );
  }
}
