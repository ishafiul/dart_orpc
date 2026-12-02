// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'hello.dart';

// **************************************************************************
// RpcDtoFieldRefGenerator
// **************************************************************************

abstract final class MessageDtoFields {
  static const message = RpcInputField<MessageDto>('message');
}

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_MessageDto _$MessageDtoFromJson(Map<String, dynamic> json) =>
    _MessageDto(message: json['message'] as String);

Map<String, dynamic> _$MessageDtoToJson(_MessageDto instance) =>
    <String, dynamic>{'message': instance.message};

// **************************************************************************
// LuthorGenerator
// **************************************************************************

// ignore: constant_identifier_names
const MessageDtoSchemaKeys = (message: "message");

final SchemaValidator $MessageDtoSchema = l
    .schema({MessageDtoSchemaKeys.message: l.string().required()})
    .withName("MessageDto");

ValidationResult<MessageDto> $MessageDtoValidate(Object? json) =>
    $MessageDtoSchema.validateSchema(json, fromJson: MessageDto.fromJson);

extension MessageDtoValidationExtension on MessageDto {
  ValidationResult<MessageDto> validateSelf() =>
      $MessageDtoValidate(_$luthorJsonMap(toJson()));
}

// ignore: constant_identifier_names
const MessageDtoErrorKeys = (message: "message");

Map<String, Object?> _$luthorJsonMap(Map<Object?, Object?> map) => {
  for (final entry in map.entries)
    entry.key.toString(): _$luthorJsonValue(entry.value),
};

Object? _$luthorJsonValue(Object? value) {
  if (value == null || value is String || value is num || value is bool) {
    return value;
  }
  if (value is Map) return _$luthorJsonMap(value);
  if (value is Iterable) {
    return [for (final item in value) _$luthorJsonValue(item)];
  }
  try {
    // ignore: avoid_dynamic_calls
    return _$luthorJsonValue((value as dynamic).toJson());
    // ignore: avoid_catching_errors
  } on NoSuchMethodError {
    return value;
  }
}
