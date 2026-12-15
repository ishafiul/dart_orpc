part of '../../rpc_module_generator.dart';

/// The expression that validates [input], a JSON value, as the union or
/// generic DTO instance [type] with the module's `LuthorDtoValidators`, and
/// decodes it. Failures are `BAD_REQUEST`s that name [label].
String _metadataDtoDecode(
  InterfaceType type, {
  required String input,
  required String label,
  required String dtoValidators,
}) {
  final typeCode = type.getDisplayString();
  final escapedLabel = _escapeDartString(label);
  return 'decodeRpcInputWithLuthor<$typeCode>(rawInput: $input, '
      "method: '$escapedLabel', validate: (json) => $dtoValidators.validate("
      "'${dtoComponentName(type)}', json, fromJson: (json) => "
      '${_jsonDecodeExpression(type, 'json', context: label)}))';
}

/// The expression that decodes [json], an expression holding a JSON value,
/// into [type]: a JSON scalar, a DTO or union with `fromJson`, or a generic
/// DTO instance, whose type arguments are decoded the same way.
///
/// [context] names the value in the error a non-object raises.
String _jsonDecodeExpression(
  DartType type,
  String json, {
  required String context,
}) {
  if (type.isDartCoreString) return '$json as String';
  if (type.isDartCoreInt) return '$json as int';
  if (type.isDartCoreDouble) return '($json as num).toDouble()';
  if (type.isDartCoreNum) return '$json as num';
  if (type.isDartCoreBool) return '$json as bool';
  final interface = type as InterfaceType;
  final object =
      "expectJsonObject($json, context: '${_escapeDartString(context)}')";
  final converters = [
    for (final argument in interface.typeArguments)
      '(json) => ${_jsonDecodeExpression(argument, 'json', context: context)}',
  ];
  return '${type.getDisplayString()}.fromJson(${[object, ...converters].join(', ')})';
}

/// The expression that encodes [value], an expression of [type], as JSON,
/// the inverse of [_jsonDecodeExpression].
String _jsonEncodeExpression(DartType type, String value) {
  if (type.isDartCoreString ||
      type.isDartCoreInt ||
      type.isDartCoreDouble ||
      type.isDartCoreNum ||
      type.isDartCoreBool) {
    return value;
  }
  final converters = [
    for (final argument in (type as InterfaceType).typeArguments)
      '(item) => ${_jsonEncodeExpression(argument, 'item')}',
  ];
  return '$value.toJson(${converters.join(', ')})';
}
