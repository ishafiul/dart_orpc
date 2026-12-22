// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'tracked_module.dart';

// **************************************************************************
// RpcDtoFieldRefGenerator
// **************************************************************************

abstract final class TrackedDtoFields {
  static const value = RpcInputField<TrackedDto>('value');
}

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

TrackedDto _$TrackedDtoFromJson(Map<String, dynamic> json) =>
    TrackedDto(value: (json['value'] as num).toInt());

Map<String, dynamic> _$TrackedDtoToJson(TrackedDto instance) =>
    <String, dynamic>{'value': instance.value};

// **************************************************************************
// LuthorGenerator
// **************************************************************************

// ignore: constant_identifier_names
const TrackedDtoSchemaKeys = (value: "value");

final SchemaValidator $TrackedDtoSchema = l
    .schema({TrackedDtoSchemaKeys.value: l.int().required()})
    .withName("TrackedDto");

ValidationResult<TrackedDto> $TrackedDtoValidate(Object? json) =>
    $TrackedDtoSchema.validateSchema(json, fromJson: TrackedDto.fromJson);

extension TrackedDtoValidationExtension on TrackedDto {
  ValidationResult<TrackedDto> validateSelf() =>
      $TrackedDtoValidate(_$luthorJsonMap(toJson()));
}

// ignore: constant_identifier_names
const TrackedDtoErrorKeys = (value: "value");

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
