// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'search_module.dart';

// **************************************************************************
// RpcDtoFieldRefGenerator
// **************************************************************************

abstract final class SearchFilterDtoFields {
  static const createdBefore = RpcInputField<SearchFilterDto>('createdBefore');
  static const limit = RpcInputField<SearchFilterDto>('limit');
  static const status = RpcInputField<SearchFilterDto>('status');
  static const tags = RpcInputField<SearchFilterDto>('tags');
}

abstract final class SearchEchoDtoFields {
  static const ids = RpcInputField<SearchEchoDto>('ids');
  static const limit = RpcInputField<SearchEchoDto>('limit');
  static const since = RpcInputField<SearchEchoDto>('since');
  static const status = RpcInputField<SearchEchoDto>('status');
  static const tags = RpcInputField<SearchEchoDto>('tags');
}

abstract final class TenantSearchDtoFields {
  static const status = RpcInputField<TenantSearchDto>('status');
  static const tenant = RpcInputField<TenantSearchDto>('tenant');
  static const text = RpcInputField<TenantSearchDto>('text');
}

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

SearchFilterDto _$SearchFilterDtoFromJson(Map<String, dynamic> json) =>
    SearchFilterDto(
      createdBefore: DateTime.parse(json['createdBefore'] as String),
      tags: (json['tags'] as List<dynamic>).map((e) => e as String).toList(),
      status: $enumDecodeNullable(_$SearchStatusEnumMap, json['status']),
      limit: (json['limit'] as num?)?.toInt() ?? 10,
    );

Map<String, dynamic> _$SearchFilterDtoToJson(SearchFilterDto instance) =>
    <String, dynamic>{
      'createdBefore': instance.createdBefore.toIso8601String(),
      'tags': instance.tags,
      'status': _$SearchStatusEnumMap[instance.status],
      'limit': instance.limit,
    };

const _$SearchStatusEnumMap = {
  SearchStatus.open: 'open',
  SearchStatus.onHold: 'on_hold',
};

SearchEchoDto _$SearchEchoDtoFromJson(
  Map<String, dynamic> json,
) => SearchEchoDto(
  ids: (json['ids'] as List<dynamic>).map((e) => (e as num).toInt()).toList(),
  tags: (json['tags'] as List<dynamic>).map((e) => e as String).toList(),
  status: $enumDecodeNullable(_$SearchStatusEnumMap, json['status']),
  since: json['since'] == null ? null : DateTime.parse(json['since'] as String),
  limit: (json['limit'] as num?)?.toInt(),
);

Map<String, dynamic> _$SearchEchoDtoToJson(SearchEchoDto instance) =>
    <String, dynamic>{
      'ids': instance.ids,
      'tags': instance.tags,
      'status': _$SearchStatusEnumMap[instance.status],
      'since': instance.since?.toIso8601String(),
      'limit': ?instance.limit,
    };

TenantSearchDto _$TenantSearchDtoFromJson(Map<String, dynamic> json) =>
    TenantSearchDto(
      tenant: (json['tenant'] as num).toInt(),
      status: $enumDecode(_$SearchStatusEnumMap, json['status']),
      text: json['text'] as String,
    );

Map<String, dynamic> _$TenantSearchDtoToJson(TenantSearchDto instance) =>
    <String, dynamic>{
      'tenant': instance.tenant,
      'status': _$SearchStatusEnumMap[instance.status]!,
      'text': instance.text,
    };

// **************************************************************************
// LuthorGenerator
// **************************************************************************

// ignore: constant_identifier_names
const SearchFilterDtoSchemaKeys = (
  createdBefore: "createdBefore",
  tags: "tags",
  status: "status",
  limit: "limit",
);

final SchemaValidator $SearchFilterDtoSchema = l
    .schema({
      SearchFilterDtoSchemaKeys.createdBefore: l.string().dateTime().required(),
      SearchFilterDtoSchemaKeys.tags: l.list(l.string().required()).required(),
      SearchFilterDtoSchemaKeys.status: l.oneOf(["open", "on_hold"]),
      SearchFilterDtoSchemaKeys.limit: l.int().min(1).max(50),
    })
    .withName("SearchFilterDto");

ValidationResult<SearchFilterDto> $SearchFilterDtoValidate(Object? json) =>
    $SearchFilterDtoSchema.validateSchema(
      json,
      fromJson: SearchFilterDto.fromJson,
    );

extension SearchFilterDtoValidationExtension on SearchFilterDto {
  ValidationResult<SearchFilterDto> validateSelf() =>
      $SearchFilterDtoValidate(_$luthorJsonMap(toJson()));
}

// ignore: constant_identifier_names
const SearchFilterDtoErrorKeys = (
  createdBefore: "createdBefore",
  tags: "tags",
  status: "status",
  limit: "limit",
);

// ignore: constant_identifier_names
const SearchEchoDtoSchemaKeys = (
  ids: "ids",
  tags: "tags",
  status: "status",
  since: "since",
  limit: "limit",
);

final SchemaValidator $SearchEchoDtoSchema = l
    .schema({
      SearchEchoDtoSchemaKeys.ids: l.list(l.int().required()).required(),
      SearchEchoDtoSchemaKeys.tags: l.list(l.string().required()).required(),
      SearchEchoDtoSchemaKeys.status: l.oneOf(["open", "on_hold"]),
      SearchEchoDtoSchemaKeys.since: l.string().dateTime(),
      SearchEchoDtoSchemaKeys.limit: l.int(),
    })
    .withName("SearchEchoDto");

ValidationResult<SearchEchoDto> $SearchEchoDtoValidate(Object? json) =>
    $SearchEchoDtoSchema.validateSchema(json, fromJson: SearchEchoDto.fromJson);

extension SearchEchoDtoValidationExtension on SearchEchoDto {
  ValidationResult<SearchEchoDto> validateSelf() =>
      $SearchEchoDtoValidate(_$luthorJsonMap(toJson()));
}

// ignore: constant_identifier_names
const SearchEchoDtoErrorKeys = (
  ids: "ids",
  tags: "tags",
  status: "status",
  since: "since",
  limit: "limit",
);

// ignore: constant_identifier_names
const TenantSearchDtoSchemaKeys = (
  tenant: "tenant",
  status: "status",
  text: "text",
);

final SchemaValidator $TenantSearchDtoSchema = l
    .schema({
      TenantSearchDtoSchemaKeys.tenant: l.int().required(),
      TenantSearchDtoSchemaKeys.status: l.oneOf(["open", "on_hold"]).required(),
      TenantSearchDtoSchemaKeys.text: l.string().required(),
    })
    .withName("TenantSearchDto");

ValidationResult<TenantSearchDto> $TenantSearchDtoValidate(Object? json) =>
    $TenantSearchDtoSchema.validateSchema(
      json,
      fromJson: TenantSearchDto.fromJson,
    );

extension TenantSearchDtoValidationExtension on TenantSearchDto {
  ValidationResult<TenantSearchDto> validateSelf() =>
      $TenantSearchDtoValidate(_$luthorJsonMap(toJson()));
}

// ignore: constant_identifier_names
const TenantSearchDtoErrorKeys = (
  tenant: "tenant",
  status: "status",
  text: "text",
);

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
