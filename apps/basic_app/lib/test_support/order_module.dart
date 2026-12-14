import 'package:dart_orpc/dart_orpc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'order_module.freezed.dart';
part 'order_module.g.dart';

const cartLocked = RpcErrorCode('CART_LOCKED', 423);

const soldOutSku = 'sold-out';
const lockedSku = 'locked';
const declinedCard = 'declined';
const _cartLockedMessage = 'The cart is being checked out elsewhere.';
const _insufficientFunds = 'insufficient_funds';

@RpcError('OUT_OF_STOCK', status: 409, message: 'The item is out of stock.')
@freezed
abstract class OutOfStock with _$OutOfStock, _$OutOfStockRpcError {
  const factory OutOfStock({required String sku, required int available}) =
      _OutOfStock;

  const OutOfStock._();

  factory OutOfStock.fromJson(Map<String, dynamic> json) =>
      _$OutOfStockFromJson(json);
}

@RpcError('PAYMENT_DECLINED', status: 402, message: 'The payment was declined.')
@JsonSerializable()
final class PaymentDeclined with _$PaymentDeclinedRpcError {
  const PaymentDeclined({required this.reason, this.retryable = false});

  factory PaymentDeclined.fromJson(Map<String, Object?> json) =>
      _$PaymentDeclinedFromJson(json);

  final String reason;
  final bool retryable;

  @override
  Map<String, Object?> toJson() => _$PaymentDeclinedToJson(this);
}

@luthor
@JsonSerializable()
final class PlaceOrderDto {
  const PlaceOrderDto({required this.sku, required this.card});

  factory PlaceOrderDto.fromJson(Map<String, Object?> json) =>
      _$PlaceOrderDtoFromJson(json);

  final String sku;
  final String card;

  Map<String, Object?> toJson() => _$PlaceOrderDtoToJson(this);
}

@Controller('order')
final class OrderController {
  @RpcMethod(
    name: 'place',
    path: RestMapping.post('/orders'),
    errors: [OutOfStock, PaymentDeclined, cartLocked],
  )
  String place(@RpcInput() PlaceOrderDto input) {
    if (input.sku == soldOutSku) {
      throw RpcException.withDetails(
        OutOfStock(sku: input.sku, available: 0),
      );
    }
    if (input.sku == lockedSku) {
      throw const RpcException(code: cartLocked, message: _cartLockedMessage);
    }
    if (input.card == declinedCard) {
      throw RpcException.withDetails(
        const PaymentDeclined(reason: _insufficientFunds),
      );
    }
    return input.sku;
  }
}

@Module(controllers: [OrderController])
final class OrderModule {
  const OrderModule();
}
