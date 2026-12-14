part of '../../rpc_module_generator.dart';

/// Immutable handoff between source analysis and Dart code emission.
///
/// Analyzer API usage belongs in `analysis/`. Emitters consume this plan instead
/// of reading annotations or rebuilding the module graph.
final class _ModuleGenerationPlan {
  const _ModuleGenerationPlan({
    required this.moduleName,
    required this.rootModule,
    required this.importedModulesWithRpcClients,
    required this.importedProviderInstantiations,
    required this.rpcClientControllers,
    required this.hasLocalRpcClientControllers,
    required this.hasImportedRpcClientControllers,
    required this.needsTransportField,
    required this.composedRpcClientGetters,
    required this.generatedNames,
    required this.openApiTitle,
    required this.openApiSchemaComponents,
    required this.dtoSchemas,
    required this.dtoSchemaPackages,
    required this.unannotatedDtoSchemas,
    required this.containerMembers,
    required this.externalProviderRequirements,
  });

  final String moduleName;
  final _ResolvedModule rootModule;
  final List<_ResolvedModule> importedModulesWithRpcClients;
  final List<_ResolvedInstantiation> importedProviderInstantiations;
  final List<_ControllerBinding> rpcClientControllers;
  final bool hasLocalRpcClientControllers;
  final bool hasImportedRpcClientControllers;
  final bool needsTransportField;
  final List<_ComposedRpcClientGetter> composedRpcClientGetters;
  final _GeneratedModuleNames generatedNames;
  final String openApiTitle;
  final List<_ResolvedOpenApiSchemaComponent> openApiSchemaComponents;

  /// Build-time schema metadata for this module's own DTOs, sorted by name.
  final List<DtoSchemaMetadata> dtoSchemas;

  /// Packages that own [dtoSchemas]; their build configuration affects the
  /// DTOs' wire names and unknown-key modes.
  final Set<String> dtoSchemaPackages;

  /// Names of [dtoSchemas] whose `@Luthor` sets no `unknownKeys`, with the
  /// package that owns each, or `null` outside any package's `lib/`.
  final Map<String, String?> unannotatedDtoSchemas;
  final List<_GeneratedContainerMember> containerMembers;
  final List<_ExternalProviderRequirement> externalProviderRequirements;

  /// Every provider the container builds, in build order: imported modules'
  /// first, then the root module's. Each can be overridden.
  List<_ResolvedInstantiation> get providerInstantiations => [
    ...importedProviderInstantiations,
    ...rootModule.providerInstantiations,
  ];
}
