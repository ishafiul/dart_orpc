// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'note_module.dart';

// **************************************************************************
// RpcDtoFieldRefGenerator
// **************************************************************************

abstract final class NoteOwnerDtoFields {
  static const owner = RpcInputField<NoteOwnerDto>('owner');
}

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

NoteOwnerDto _$NoteOwnerDtoFromJson(Map<String, dynamic> json) =>
    NoteOwnerDto(owner: json['owner'] as String);

Map<String, dynamic> _$NoteOwnerDtoToJson(NoteOwnerDto instance) =>
    <String, dynamic>{'owner': instance.owner};

// **************************************************************************
// LuthorGenerator
// **************************************************************************

// ignore: constant_identifier_names
const NoteOwnerDtoSchemaKeys = (owner: "owner");

final SchemaValidator $NoteOwnerDtoSchema = l
    .schema({NoteOwnerDtoSchemaKeys.owner: l.string().required()})
    .withName("NoteOwnerDto");

ValidationResult<NoteOwnerDto> $NoteOwnerDtoValidate(Object? json) =>
    $NoteOwnerDtoSchema.validateSchema(json, fromJson: NoteOwnerDto.fromJson);

extension NoteOwnerDtoValidationExtension on NoteOwnerDto {
  ValidationResult<NoteOwnerDto> validateSelf() =>
      $NoteOwnerDtoValidate(_$luthorJsonMap(toJson()));
}

// ignore: constant_identifier_names
const NoteOwnerDtoErrorKeys = (owner: "owner");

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
