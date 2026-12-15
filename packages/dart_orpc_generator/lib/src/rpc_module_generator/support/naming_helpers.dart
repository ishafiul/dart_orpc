part of '../../rpc_module_generator.dart';

String _rootClientNameFor(
  String moduleName, {
  Set<String> reservedNames = const {},
}) {
  var candidate =
      moduleName.endsWith('Module') && moduleName.length > 'Module'.length
      ? '${moduleName.substring(0, moduleName.length - 'Module'.length)}Client'
      : '${moduleName}Client';
  if (!reservedNames.contains(candidate)) {
    return candidate;
  }
  candidate = '${candidate}Root';
  if (!reservedNames.contains(candidate)) {
    return candidate;
  }
  var suffix = 2;
  var uniqueCandidate = '$candidate$suffix';
  while (reservedNames.contains(uniqueCandidate)) {
    suffix += 1;
    uniqueCandidate = '$candidate$suffix';
  }
  return uniqueCandidate;
}

String _openApiTitleFor(String moduleName) {
  if (moduleName.endsWith('Module') && moduleName.length > 'Module'.length) {
    return '${moduleName.substring(0, moduleName.length - 'Module'.length)} API';
  }
  return '$moduleName API';
}

List<_ResolvedOpenApiSchemaComponent> _collectOpenApiSchemaComponents(
  List<_ControllerBinding> controllerBindings,
) {
  final components = <String, _ResolvedOpenApiSchemaComponent>{};

  late final void Function(Element? element, {bool isErrorDetails})
  addComponent;
  late final void Function(DartType type) collectRecursive;

  // `@RpcError` details are described whether or not they use luthor.
  addComponent = (Element? element, {bool isErrorDetails = false}) {
    if (element == null) return;
    final name = element.displayName;
    if (components.containsKey(name)) {
      return;
    }
    if (!isErrorDetails && !_luthorChecker.hasAnnotationOfExact(element)) {
      return;
    }

    components[name] = _ResolvedOpenApiSchemaComponent(
      name: name,
      type: element is InterfaceElement ? element.thisType : null,
    );

    if (element is InterfaceElement) {
      for (final field in element.fields) {
        if (!field.isStatic && !field.displayName.startsWith('_')) {
          collectRecursive(field.type);
        }
      }
      for (final getter in element.getters) {
        if (!getter.isStatic &&
            !getter.displayName.startsWith('_') &&
            getter.displayName != 'hashCode' &&
            getter.displayName != 'runtimeType') {
          collectRecursive(getter.returnType);
        }
      }
      for (final constructor in element.constructors) {
        for (final parameter in constructor.formalParameters) {
          if (!parameter.displayName.startsWith('_')) {
            collectRecursive(parameter.type);
          }
        }
      }
    }
  };

  collectRecursive = (DartType type) {
    final element = type.element;
    if (element == null) {
      return;
    }

    if (type is InterfaceType) {
      for (final typeArgument in type.typeArguments) {
        collectRecursive(typeArgument);
      }
    }

    addComponent(element);
  };

  // Unions and generic DTO instances are validated from their metadata, so
  // they are described for every procedure, not only REST ones.
  void addMetadataDto(InterfaceType? type) {
    if (type == null) return;
    components.putIfAbsent(
      dtoComponentName(type),
      () => _ResolvedOpenApiSchemaComponent(
        name: dtoComponentName(type),
        type: type,
      ),
    );
  }

  for (final controller in controllerBindings) {
    for (final procedure in controller.procedures) {
      // Errors are documented for /rpc/{method} too.
      for (final error in procedure.errors) {
        addComponent(error.detailsElement, isErrorDetails: true);
      }
      addMetadataDto(procedure.inputMetadataDto);
      addMetadataDto(procedure.outputMetadataDto);
      for (final parameter in procedure.restInvocationParameters) {
        addMetadataDto(parameter.metadataDto);
      }
      // Every procedure's DTOs are described, REST or not: the registry is
      // what tool hosts (LLM tools, MCP) build input schemas from.
      if (procedure.outputUsesLuthor) {
        if (procedure.outputTypeElement != null) {
          collectRecursive(
            (procedure.outputTypeElement as InterfaceElement).thisType,
          );
        }
      }
      if (procedure.inputUsesLuthor) {
        if (procedure.inputTypeElement != null) {
          collectRecursive(
            (procedure.inputTypeElement as InterfaceElement).thisType,
          );
        }
      }
      if (procedure.path == null) {
        continue;
      }
      for (final parameter in procedure.restInvocationParameters) {
        if (parameter.source == _InvocationParameterSourceKind.body &&
            parameter.usesLuthor) {
          if (parameter.typeElement != null) {
            collectRecursive(
              (parameter.typeElement as InterfaceElement).thisType,
            );
          }
        }
      }
    }
  }

  return components.values.toList(growable: false)
    ..sort((left, right) => left.name.compareTo(right.name));
}

String _clientClassNameFor(String controllerName) {
  if (controllerName.endsWith('Controller') &&
      controllerName.length > 'Controller'.length) {
    return '${controllerName.substring(0, controllerName.length - 'Controller'.length)}Client';
  }
  return '${controllerName}Client';
}

String _clientGetterNameFor(String namespace) {
  final candidate = namespace
      .split(RegExp(r'[./]'))
      .where((segment) => segment.isNotEmpty)
      .last;
  final sanitized = candidate.replaceAll(RegExp(r'[^A-Za-z0-9_]'), '_');
  final prefixed = RegExp(r'^[A-Za-z_]').hasMatch(sanitized)
      ? sanitized
      : 'rpc_$sanitized';
  return _lowerCamel(prefixed);
}

String _uniqueName(String candidate, Set<String> usedNames) {
  var name = candidate;
  var suffix = 2;
  while (!usedNames.add(name)) {
    name = '$candidate$suffix';
    suffix += 1;
  }
  return name;
}

String _lowerCamel(String value) {
  return value.isEmpty
      ? value
      : '${value[0].toLowerCase()}${value.substring(1)}';
}

String _camelCase(String value) => _lowerCamel(value);

String _pascalCase(String value) {
  if (value.isEmpty) return value;
  return '${value[0].toUpperCase()}${value.substring(1)}';
}

String _publicProcedureRegistryFactoryNameFor(String moduleName) =>
    'dartOrpcCreate${moduleName}ProcedureRegistry';
String _publicRestRouteRegistryFactoryNameFor(String moduleName) =>
    'dartOrpcCreate${moduleName}RestRouteRegistry';
String _publicModuleRuntimeFactoryNameFor(String moduleName) =>
    'dartOrpcCreate${moduleName}Runtime';
String _publicProcedureMetadataRegistryFactoryNameFor(String moduleName) =>
    'dartOrpcCreate${moduleName}ProcedureMetadataRegistry';
String _publicDtoSchemaRegistryFactoryNameFor(String moduleName) =>
    'dartOrpcCreate${moduleName}DtoSchemaRegistry';
String _publicLocalDtoSchemaRegistryFactoryNameFor(String moduleName) =>
    'dartOrpcCreate${moduleName}LocalDtoSchemaRegistry';
String _publicOpenApiDocumentFactoryNameFor(String moduleName) =>
    'dartOrpcCreate${moduleName}OpenApiDocument';
String _publicBuildAppFactoryNameFor(String moduleName) =>
    'dartOrpcBuild${moduleName}RpcApp';

List<_ComposedRpcClientGetter> _resolveComposedRpcClientGetters(
  _ResolvedModule rootModule, {
  required InterfaceElement moduleElement,
}) {
  final getters = <String, _ComposedRpcClientGetter>{};

  for (final importedModule in rootModule.importedModules) {
    final importedClientFieldName =
        '_${_camelCase(importedModule.displayName)}Client';
    for (final controller in importedModule.rpcCompatibleControllers) {
      final getterName = controller.clientGetterName;
      final nextGetter = _ComposedRpcClientGetter(
        controllerTypeName: controller.typeName,
        clientClassName: controller.clientClassName,
        clientGetterName: getterName,
        initializerExpression: '$importedClientFieldName.$getterName',
      );
      _recordComposedRpcClientGetter(
        getters,
        nextGetter,
        moduleElement: moduleElement,
      );
    }
  }

  for (final controller in rootModule.controllerBindings.where(
    (controller) => controller.rpcCompatibleProcedures.isNotEmpty,
  )) {
    _recordComposedRpcClientGetter(
      getters,
      _ComposedRpcClientGetter(
        controllerTypeName: controller.typeName,
        clientClassName: controller.clientClassName,
        clientGetterName: controller.clientGetterName,
        initializerExpression: '${controller.clientClassName}(_transports)',
      ),
      moduleElement: moduleElement,
    );
  }

  return getters.values.toList(growable: false);
}

void _recordComposedRpcClientGetter(
  Map<String, _ComposedRpcClientGetter> getters,
  _ComposedRpcClientGetter nextGetter, {
  required InterfaceElement moduleElement,
}) {
  final getterName = nextGetter.clientGetterName;
  final existingGetter = getters[getterName];
  if (existingGetter == null) {
    getters[getterName] = nextGetter;
    return;
  }
  // A module imported along several paths is resolved once, so its
  // controller can arrive through more than one imported client. Keep the
  // first path; only a different controller with the same namespace is a
  // conflict.
  if (existingGetter.controllerTypeName == nextGetter.controllerTypeName) {
    return;
  }
  throw InvalidGenerationSourceError(
    'Module "${moduleElement.displayName}" resolves RPC client namespace '
    '"$getterName" from more than one source.',
    element: moduleElement,
  );
}

/// Names visible without a prefix in [library]: its own top-level
/// declarations and everything its unprefixed imports bring in.
///
/// The generated library imports these libraries and is imported next to
/// them, so a public class it declares must not reuse one of these names.
Set<String> _topLevelNamesOf(LibraryElement library) {
  final names = <String>{
    for (final MapEntry(:key, :value)
        in library.exportNamespace.definedNames2.entries)
      // Skip this generator's own earlier output, or the name would change
      // on every rebuild.
      if (!_isGeneratedOrpcLibrary(value)) key,
  };
  for (
    LibraryFragment? fragment = library.firstFragment;
    fragment != null;
    fragment = fragment.nextFragment
  ) {
    for (final import in fragment.libraryImports) {
      if (import.prefix == null) {
        names.addAll(import.namespace.definedNames2.keys);
      }
    }
  }
  return names;
}

bool _isGeneratedOrpcLibrary(Element element) =>
    element.firstFragment.libraryFragment?.source.uri.path.endsWith(
      '.orpc.dart',
    ) ??
    false;
