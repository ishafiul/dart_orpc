import 'package:dart_orpc_core/dart_orpc_core.dart';

/// Converts the text of one REST path, query or header value into a [T].
///
/// Generated REST routes pick one per parameter from its declared type: the
/// scalar codecs below, [dateTime], or [RestValueCodec.oneOf] for an enum.
abstract base class RestValueCodec<T extends Object> {
  const RestValueCodec();

  /// Decodes values `oneOf` accepts: each key is the text a client sends,
  /// its value what the parameter receives.
  const factory RestValueCodec.oneOf(Map<String, T> values) = _OneOfCodec<T>;

  /// Any text, unchanged.
  static const RestValueCodec<String> string = _ParsedCodec(
    'a string',
    _identity,
  );

  /// A decimal integer, such as `42` or `-7`, that fits an [int]. Not a
  /// leading `+`, a hexadecimal spelling, or surrounding whitespace.
  static const RestValueCodec<int> integer = _ParsedCodec(
    'a valid int',
    _parseInt,
  );

  /// A number as JSON spells it, such as `4.5`, `7` or `1e3`. Not `NaN` or an
  /// infinity, and not a number too large for a finite [double].
  static const RestValueCodec<double> number = _ParsedCodec(
    'a valid double',
    _parseDouble,
  );

  /// `true`, `false`, `1` or `0`, in any letter case.
  static const RestValueCodec<bool> boolean = _ParsedCodec(
    'a valid bool',
    _parseBool,
  );

  /// An RFC 3339 date-time with a UTC offset, such as `2026-01-31T09:30:00Z`
  /// or `2026-01-31T11:30:00.5+02:00`: the OpenAPI `date-time` format.
  ///
  /// Not a date alone, a time without seconds or an offset, a space for the
  /// `T`, or a compact form such as `20260131T093000Z`: without an offset the
  /// same text would mean a different instant on each server. Seconds run to
  /// `59`; a fraction keeps up to microseconds.
  static const RestValueCodec<DateTime> dateTime = _ParsedCodec(
    _dateTimeExpected,
    _parseDateTime,
  );

  /// A [dateTime], kept as its text for a DTO's `DateTime` field to decode,
  /// with a lowercase `t` or `z` written in uppercase.
  static const RestValueCodec<String> dateTimeText = _ParsedCodec(
    _dateTimeExpected,
    _dateTimeText,
  );

  /// What a valid value looks like, for error messages: "must be [expected]".
  String get expected;

  /// [text] as a [T], or `null` when it is not a valid value.
  T? parse(String text);
}

final class _ParsedCodec<T extends Object> extends RestValueCodec<T> {
  const _ParsedCodec(this.expected, this._parse);

  @override
  final String expected;

  final T? Function(String text) _parse;

  @override
  T? parse(String text) => _parse(text);
}

final class _OneOfCodec<T extends Object> extends RestValueCodec<T> {
  const _OneOfCodec(this._values);

  final Map<String, T> _values;

  @override
  String get expected => 'one of: ${_values.keys.join(', ')}';

  @override
  T? parse(String text) => _values[text];
}

String _identity(String text) => text;

final _decimalInt = RegExp(r'^-?[0-9]+$');

/// `null` when [text] is out of range: [int.tryParse] checks that itself.
int? _parseInt(String text) =>
    _decimalInt.hasMatch(text) ? int.tryParse(text, radix: 10) : null;

/// The `number` grammar of RFC 8259, section 6.
final _jsonNumber = RegExp(
  r'^-?(?:0|[1-9][0-9]*)(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?$',
);

double? _parseDouble(String text) {
  if (!_jsonNumber.hasMatch(text)) return null;
  final value = double.parse(text);
  return value.isFinite ? value : null;
}

bool? _parseBool(String text) => switch (text.toLowerCase()) {
  'true' || '1' => true,
  'false' || '0' => false,
  _ => null,
};

const _dateTimeExpected =
    'an RFC 3339 date-time with an offset, such as 2026-01-31T09:30:00Z';

/// The `date-time` grammar of RFC 3339, section 5.6.
final _rfc3339DateTime = RegExp(
  r'^([0-9]{4})-([0-9]{2})-([0-9]{2})[Tt]([0-9]{2}):([0-9]{2}):([0-9]{2})'
  r'(?:\.[0-9]+)?(?:[Zz]|[+-]([0-9]{2}):([0-9]{2}))$',
);

/// [text] with `T` and `Z` in uppercase, or `null` when it is not an RFC 3339
/// date-time or names a day or time that does not exist.
String? _dateTimeText(String text) {
  final match = _rfc3339DateTime.firstMatch(text);
  if (match == null) return null;
  int part(int group) => int.parse(match.group(group) ?? '0');
  final year = part(1);
  final month = part(2);
  if (month < 1 || month > 12) return null;
  final day = part(3);
  if (day < 1 || day > DateTime.utc(year, month + 1, 0).day) return null;
  if (part(4) > 23 || part(5) > 59 || part(6) > 59) return null;
  if (part(7) > 23 || part(8) > 59) return null;
  return text.toUpperCase();
}

DateTime? _parseDateTime(String text) => switch (_dateTimeText(text)) {
  final valid? => DateTime.parse(valid),
  null => null,
};

/// Decodes the required REST value [rawValue] with [codec].
///
/// A missing value fails with a `required` issue and an invalid one with an
/// `invalidType` issue, both `BAD_REQUEST`. The issue path is [inputKey], the
/// DTO JSON key the value fills, or else [name], the parameter's wire name.
/// [source] names where the value comes from, such as `query parameter`.
T decodeRestValue<T extends Object>({
  required String? rawValue,
  required RestValueCodec<T> codec,
  required String source,
  required String name,
  required String route,
  String? inputKey,
}) {
  if (rawValue == null) {
    throw restDecodingError(
      'Missing required $source "$name" for "$route".',
      path: [inputKey ?? name],
      code: 'required',
    );
  }
  return _parse(
    rawValue,
    codec,
    source: source,
    name: name,
    route: route,
    path: [inputKey ?? name],
  );
}

/// Like [decodeRestValue], but a missing value is `null`.
T? decodeOptionalRestValue<T extends Object>({
  required String? rawValue,
  required RestValueCodec<T> codec,
  required String source,
  required String name,
  required String route,
  String? inputKey,
}) => rawValue == null
    ? null
    : decodeRestValue(
        rawValue: rawValue,
        codec: codec,
        source: source,
        name: name,
        route: route,
        inputKey: inputKey,
      );

/// Decodes a repeated REST query parameter, such as `?tag=a&tag=b`, with
/// [codec]. [rawValues] is every value sent under the name, in order.
///
/// A parameter that is not sent fails with a `required` issue; an invalid
/// element fails with an `invalidType` issue whose path ends with the
/// element's index. See [decodeRestValue].
List<T> decodeRestValues<T extends Object>({
  required List<String>? rawValues,
  required RestValueCodec<T> codec,
  required String source,
  required String name,
  required String route,
  String? inputKey,
}) {
  final key = inputKey ?? name;
  if (rawValues == null) {
    throw restDecodingError(
      'Missing required $source "$name" for "$route".',
      path: [key],
      code: 'required',
    );
  }
  return List.unmodifiable([
    for (final (index, rawValue) in rawValues.indexed)
      _parse(
        rawValue,
        codec,
        source: source,
        name: name,
        route: route,
        path: [key, index],
      ),
  ]);
}

/// Like [decodeRestValues], but a parameter that is not sent is `null`.
List<T>? decodeOptionalRestValues<T extends Object>({
  required List<String>? rawValues,
  required RestValueCodec<T> codec,
  required String source,
  required String name,
  required String route,
  String? inputKey,
}) => rawValues == null
    ? null
    : decodeRestValues(
        rawValues: rawValues,
        codec: codec,
        source: source,
        name: name,
        route: route,
        inputKey: inputKey,
      );

T _parse<T extends Object>(
  String rawValue,
  RestValueCodec<T> codec, {
  required String source,
  required String name,
  required String route,
  required List<Object> path,
}) {
  if (codec.parse(rawValue) case final value?) return value;
  throw restDecodingError(
    '$source "$name" for "$route" must be ${codec.expected}.',
    path: path,
    code: 'invalidType',
  );
}

/// A `BAD_REQUEST` carrying one validation issue at [path]. Not exported.
RpcException restDecodingError(
  String message, {
  required List<Object> path,
  required String code,
}) {
  return RpcException.badRequest(
    message,
    details: rpcValidationIssueDetails([
      RpcValidationIssue(path: path, code: code, message: message),
    ]),
  );
}
