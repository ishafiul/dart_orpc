// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'order_module.dart';

// **************************************************************************
// RpcDtoFieldRefGenerator
// **************************************************************************

abstract final class PaymentDeclinedFields {
  static const reason = RpcInputField<PaymentDeclined>('reason');
  static const retryable = RpcInputField<PaymentDeclined>('retryable');
}

abstract final class PlaceOrderDtoFields {
  static const card = RpcInputField<PlaceOrderDto>('card');
  static const sku = RpcInputField<PlaceOrderDto>('sku');
}

// **************************************************************************
// RpcErrorDetailsGenerator
// **************************************************************************

mixin _$OutOfStockRpcError implements RpcErrorDetails {
  @override
  RpcErrorCode get code => const RpcErrorCode('OUT_OF_STOCK', 409);

  @override
  String get defaultMessage => 'The item is out of stock.';
}

extension OutOfStockRpcError on RpcException {
  /// The details of this `OUT_OF_STOCK` error, or `null` for
  /// another error or for details that don't decode.
  OutOfStock? get outOfStock {
    final details = this.details;
    if (code.wireName != 'OUT_OF_STOCK' || details == null) return null;
    try {
      return OutOfStock.fromJson(details);
    } on Object {
      return null;
    }
  }
}

mixin _$PaymentDeclinedRpcError implements RpcErrorDetails {
  @override
  RpcErrorCode get code => const RpcErrorCode('PAYMENT_DECLINED', 402);

  @override
  String get defaultMessage => 'The payment was declined.';
}

extension PaymentDeclinedRpcError on RpcException {
  /// The details of this `PAYMENT_DECLINED` error, or `null` for
  /// another error or for details that don't decode.
  PaymentDeclined? get paymentDeclined {
    final details = this.details;
    if (code.wireName != 'PAYMENT_DECLINED' || details == null) return null;
    try {
      return PaymentDeclined.fromJson(details);
    } on Object {
      return null;
    }
  }
}

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

PaymentDeclined _$PaymentDeclinedFromJson(Map<String, dynamic> json) =>
    PaymentDeclined(
      reason: json['reason'] as String,
      retryable: json['retryable'] as bool? ?? false,
    );

Map<String, dynamic> _$PaymentDeclinedToJson(PaymentDeclined instance) =>
    <String, dynamic>{
      'reason': instance.reason,
      'retryable': instance.retryable,
    };

PlaceOrderDto _$PlaceOrderDtoFromJson(Map<String, dynamic> json) =>
    PlaceOrderDto(sku: json['sku'] as String, card: json['card'] as String);

Map<String, dynamic> _$PlaceOrderDtoToJson(PlaceOrderDto instance) =>
    <String, dynamic>{'sku': instance.sku, 'card': instance.card};

_OutOfStock _$OutOfStockFromJson(Map<String, dynamic> json) => _OutOfStock(
  sku: json['sku'] as String,
  available: (json['available'] as num).toInt(),
);

Map<String, dynamic> _$OutOfStockToJson(_OutOfStock instance) =>
    <String, dynamic>{'sku': instance.sku, 'available': instance.available};

// **************************************************************************
// LuthorGenerator
// **************************************************************************

// ignore: constant_identifier_names
const PlaceOrderDtoSchemaKeys = (sku: "sku", card: "card");

final SchemaValidator $PlaceOrderDtoSchema = l
    .schema({
      PlaceOrderDtoSchemaKeys.sku: l.string().required(),
      PlaceOrderDtoSchemaKeys.card: l.string().required(),
    })
    .withName("PlaceOrderDto");

ValidationResult<PlaceOrderDto> $PlaceOrderDtoValidate(Object? json) =>
    $PlaceOrderDtoSchema.validateSchema(json, fromJson: PlaceOrderDto.fromJson);

extension PlaceOrderDtoValidationExtension on PlaceOrderDto {
  ValidationResult<PlaceOrderDto> validateSelf() =>
      $PlaceOrderDtoValidate(_$luthorJsonMap(toJson()));
}

// ignore: constant_identifier_names
const PlaceOrderDtoErrorKeys = (sku: "sku", card: "card");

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
