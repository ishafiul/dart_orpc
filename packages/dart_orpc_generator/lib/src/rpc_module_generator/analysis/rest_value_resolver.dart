part of '../../rpc_module_generator.dart';

/// The types a REST path, query or header value can decode into.
enum _RestScalarKind { string, integer, number, boolean, dateTime, enumeration }

/// What one REST path, query or header value decodes into: a scalar,
/// `DateTime` or enum, or, for query parameters only, a list of them sent as
/// a repeated parameter (`?tag=a&tag=b`).
final class _RestValue {
  const _RestValue({
    required this.kind,
    required this.isList,
    required this.nullable,
    this.enumTypeName,
    this.enumConstants = const [],
  });

  final _RestScalarKind kind;
  final bool isList;

  /// Whether the parameter may be absent.
  final bool nullable;

  /// The enum's Dart name, for [_RestScalarKind.enumeration].
  final String? enumTypeName;

  /// Each enum constant's Dart name and JSON value, in declaration order.
  final List<(String name, Object jsonValue)> enumConstants;

  /// The value's JSON type, as DTO metadata describes it, for OpenAPI.
  DtoFieldType get dtoType {
    final DtoFieldType scalar = switch (kind) {
      _RestScalarKind.string || _RestScalarKind.dateTime => const DtoStringType(),
      _RestScalarKind.integer => const DtoIntegerType(),
      _RestScalarKind.number => const DtoNumberType(),
      _RestScalarKind.boolean => const DtoBooleanType(),
      _RestScalarKind.enumeration => DtoEnumType([
        for (final (_, jsonValue) in enumConstants) jsonValue,
      ]),
    };
    return isList ? DtoListType(scalar) : scalar;
  }

  /// The string format of the value, or of each element of a list.
  DtoStringFormat? get format =>
      kind == _RestScalarKind.dateTime ? DtoStringFormat.dateTime : null;

  /// The `RestValueCodec` expression that decodes one value.
  ///
  /// With [asJson], the codec yields the value's JSON form, for a DTO field
  /// that the DTO decodes afterwards: a date-time stays text and an enum
  /// becomes its JSON value. Otherwise it yields the Dart value.
  String codecExpression({required bool asJson}) => switch (kind) {
    _RestScalarKind.string => 'RestValueCodec.string',
    _RestScalarKind.integer => 'RestValueCodec.integer',
    _RestScalarKind.number => 'RestValueCodec.number',
    _RestScalarKind.boolean => 'RestValueCodec.boolean',
    _RestScalarKind.dateTime =>
      asJson ? 'RestValueCodec.dateTimeText' : 'RestValueCodec.dateTime',
    _RestScalarKind.enumeration =>
      'const RestValueCodec.oneOf({${[
        for (final (name, jsonValue) in enumConstants)
          "'${_escapeDartString('$jsonValue')}': "
              '${asJson ? _jsonLiteral(jsonValue) : '$enumTypeName.$name'}',
      ].join(', ')}})',
  };

  /// The call that decodes this value from [raw], an expression of type
  /// `String?`, or `List<String>?` for a list.
  String decodeExpression(
    String raw, {
    required bool asJson,
    required String source,
    required String name,
    required String route,
    String? inputKey,
  }) {
    final function = switch ((isList, nullable)) {
      (false, false) => 'decodeRestValue',
      (false, true) => 'decodeOptionalRestValue',
      (true, false) => 'decodeRestValues',
      (true, true) => 'decodeOptionalRestValues',
    };
    final rawArgument = isList ? 'rawValues' : 'rawValue';
    return '$function($rawArgument: $raw, '
        'codec: ${codecExpression(asJson: asJson)}, '
        "source: '$source', name: '${_escapeDartString(name)}',"
        '${_inputKeyArgument(inputKey, wireName: name)}'
        " route: '${_escapeDartString(route)}')";
  }
}

/// The ` inputKey: '...',` argument naming the DTO JSON key a value fills, or
/// nothing when that key is the value's [wireName].
String _inputKeyArgument(String? inputKey, {required String wireName}) =>
    inputKey == null || inputKey == wireName
    ? ''
    : " inputKey: '${_escapeDartString(inputKey)}',";

String _jsonLiteral(Object value) =>
    value is String ? "'${_escapeDartString(value)}'" : '$value';

/// What [type] decodes into as a REST value, or `null` when it has no text
/// form. A list is described only when [allowList] is set; its elements must
/// not be nullable. [fail] reports an enum whose JSON values cannot be
/// described. With [optional], the value may be absent even when [type] is
/// not nullable.
_RestValue? _restValueOf(
  DartType type, {
  required bool allowList,
  required Never Function(String problem) fail,
  bool optional = false,
}) {
  final nullable =
      optional || type.nullabilitySuffix == NullabilitySuffix.question;
  if (type is InterfaceType && type.isDartCoreList) {
    final element = type.typeArguments.single;
    if (!allowList ||
        element.nullabilitySuffix == NullabilitySuffix.question) {
      return null;
    }
    final scalar = _restScalarOf(element, fail: fail);
    return scalar == null
        ? null
        : _RestValue(
            kind: scalar.kind,
            isList: true,
            nullable: nullable,
            enumTypeName: scalar.enumTypeName,
            enumConstants: scalar.enumConstants,
          );
  }
  final scalar = _restScalarOf(type, fail: fail);
  return scalar == null
      ? null
      : _RestValue(
          kind: scalar.kind,
          isList: false,
          nullable: nullable,
          enumTypeName: scalar.enumTypeName,
          enumConstants: scalar.enumConstants,
        );
}

_RestValue? _restScalarOf(
  DartType type, {
  required Never Function(String problem) fail,
}) {
  if (type is! InterfaceType) return null;
  final element = type.element;
  final kind = switch (type) {
    _ when type.isDartCoreString => _RestScalarKind.string,
    _ when type.isDartCoreInt => _RestScalarKind.integer,
    _ when type.isDartCoreDouble => _RestScalarKind.number,
    _ when type.isDartCoreBool => _RestScalarKind.boolean,
    _ when element.displayName == 'DateTime' && element.library.isDartCore =>
      _RestScalarKind.dateTime,
    _ when element is EnumElement => _RestScalarKind.enumeration,
    _ => null,
  };
  if (kind == null) return null;
  if (element is! EnumElement) {
    return _RestValue(kind: kind, isList: false, nullable: false);
  }
  final jsonValues = jsonEnumValues(
    element,
    fail: (problem) => fail('enum "${element.displayName}", whose $problem'),
  );
  return _RestValue(
    kind: kind,
    isList: false,
    nullable: false,
    enumTypeName: element.displayName,
    enumConstants: [
      for (final (index, constant) in element.constants.indexed)
        (constant.displayName, jsonValues[index]),
    ],
  );
}

/// The supported REST value types, for error messages.
String _supportedRestValueTypes({required bool allowList}) =>
    'String, int, double, bool, DateTime, or an enum'
    '${allowList ? ', or a List of those' : ''}';
