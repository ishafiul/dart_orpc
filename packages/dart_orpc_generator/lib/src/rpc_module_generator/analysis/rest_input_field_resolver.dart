part of '../../rpc_module_generator.dart';

_ResolvedRestInputField _resolvePathFieldFromBinding(
  _ResolvedRpcInputField binding, {
  required Map<String, _ResolvedDtoField> fieldByName,
  required String methodName,
  required Element element,
}) {
  return _resolveRestInputFieldBinding(
    binding,
    fieldByName: fieldByName,
    sourceLabel: 'path parameter',
    methodName: methodName,
    element: element,
  );
}

_ResolvedRestInputField _resolveRestInputFieldBinding(
  _ResolvedRpcInputField binding, {
  required Map<String, _ResolvedDtoField> fieldByName,
  required String sourceLabel,
  required String methodName,
  required Element element,
  bool allowCustomWireName = true,
  bool requiresScalar = true,
}) {
  final field = fieldByName[binding.fieldName]!;
  final value = requiresScalar
      ? _restValueOfField(
          field,
          sourceLabel: sourceLabel,
          methodName: methodName,
          element: element,
        )
      : null;
  if (!allowCustomWireName && binding.wireName != binding.fieldName) {
    throw InvalidGenerationSourceError(
      'REST-enabled RPC method "$methodName" does not support custom $sourceLabel names for DTO field "${binding.fieldName}".',
      element: element,
    );
  }
  return _ResolvedRestInputField(
    name: field.name,
    jsonKey: field.jsonKey,
    typeCode: field.typeCode,
    wireName: binding.wireName,
    value: value,
    schema: field.schema,
  );
}

/// What [field] decodes into when bound to a [sourceLabel]; only query
/// parameters may be lists. A field the DTO lets input omit, such as one
/// with a default, may be absent.
_RestValue _restValueOfField(
  _ResolvedDtoField field, {
  required String sourceLabel,
  required String methodName,
  required Element element,
}) {
  Never fail(String problem) => throw InvalidGenerationSourceError(
    'REST-enabled RPC method "$methodName" cannot bind input DTO field '
    '"${field.name}" to a $sourceLabel: it uses $problem.',
    element: element,
  );
  final allowList = sourceLabel == 'query parameter';
  return _restValueOf(
        field.type,
        allowList: allowList,
        fail: fail,
        // A route only matches with every path parameter present.
        optional:
            sourceLabel != 'path parameter' && field.schema?.required == false,
      ) ??
      (throw InvalidGenerationSourceError(
        'REST-enabled RPC method "$methodName" only supports '
        '${_supportedRestValueTypes(allowList: allowList)} input DTO fields '
        'for $sourceLabel binding. Unsupported field: "${field.name}".',
        element: element,
      ));
}
