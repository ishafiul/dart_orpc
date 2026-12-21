part of '../../rpc_module_generator.dart';

void _validateUniqueProcedureContracts(
  _ResolvedModule rootModule, {
  required InterfaceElement moduleElement,
}) {
  final rpcOwners = <String, String>{};
  final restOwners = <String, String>{};
  final restShapes = <String, (List<String>, String, String)>{};
  final apiKeySchemes = <String, (String, String)>{};

  for (final controller in rootModule.allControllers) {
    for (final procedure in controller.procedures) {
      final owner = '${controller.typeName}.${procedure.methodName}';
      if (procedure.supportsRpcGeneration) {
        _recordUniqueContract(
          rpcOwners,
          signature: procedure.rpcMethod,
          owner: owner,
          description: 'RPC method',
          moduleElement: moduleElement,
        );
      }

      if (procedure.apiKeyAuth case final apiKey?) {
        final (header, firstOwner) = apiKeySchemes.putIfAbsent(
          apiKey.scheme,
          () => (apiKey.header, owner),
        );
        if (header != apiKey.header) {
          throw InvalidGenerationSourceError(
            'Module "${moduleElement.displayName}" uses the API key scheme '
            '"${apiKey.scheme}" for header "$header" in $firstOwner and for '
            '"${apiKey.header}" in $owner. Give each header its own scheme.',
            element: moduleElement,
          );
        }
      }

      final path = procedure.path;
      if (path != null) {
        _recordUniqueContract(
          restOwners,
          signature: path.route.signature(path.method),
          owner: owner,
          description: 'REST route',
          moduleElement: moduleElement,
        );
        final (names, firstPath, firstOwner) = restShapes.putIfAbsent(
          path.route.collisionPath,
          () => (path.route.parameterNames, path.route.path, owner),
        );
        if (!_sameNames(names, path.route.parameterNames)) {
          throw InvalidGenerationSourceError(
            'Module "${moduleElement.displayName}" maps REST route '
            '"$firstPath" in $firstOwner and "${path.route.path}" in $owner, '
            'which match the same paths but name their parameters '
            'differently. OpenAPI documents them as one path, so use the same '
            'parameter names in both.',
            element: moduleElement,
          );
        }
      }
    }
  }
}

void _recordUniqueContract(
  Map<String, String> owners, {
  required String signature,
  required String owner,
  required String description,
  required InterfaceElement moduleElement,
}) {
  final existingOwner = owners[signature];
  if (existingOwner == null) {
    owners[signature] = owner;
    return;
  }

  throw InvalidGenerationSourceError(
    'Module "${moduleElement.displayName}" declares duplicate $description '
    '"$signature" in $existingOwner and $owner.',
    element: moduleElement,
  );
}

bool _sameNames(List<String> left, List<String> right) {
  if (left.length != right.length) return false;
  for (var index = 0; index < left.length; index++) {
    if (left[index] != right[index]) return false;
  }
  return true;
}
