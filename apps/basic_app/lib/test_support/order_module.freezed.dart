// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'order_module.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$OutOfStock {

 String get sku; int get available;
/// Create a copy of OutOfStock
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$OutOfStockCopyWith<OutOfStock> get copyWith => _$OutOfStockCopyWithImpl<OutOfStock>(this as OutOfStock, _$identity);

  /// Serializes this OutOfStock to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as OutOfStock;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is OutOfStock&&(identical(other.sku, _this.sku) || other.sku == _this.sku)&&(identical(other.available, _this.available) || other.available == _this.available));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as OutOfStock;
  return Object.hash(runtimeType,_this.sku,_this.available);
}

@override
String toString() {
  final _this = this as OutOfStock;
  return 'OutOfStock(sku: ${_this.sku}, available: ${_this.available})';
}


}

/// @nodoc
abstract mixin class $OutOfStockCopyWith<$Res>  {
  factory $OutOfStockCopyWith(OutOfStock value, $Res Function(OutOfStock) _then) = _$OutOfStockCopyWithImpl;
@useResult
$Res call({
 String sku, int available
});




}
/// @nodoc
class _$OutOfStockCopyWithImpl<$Res>
    implements $OutOfStockCopyWith<$Res> {
  _$OutOfStockCopyWithImpl(this._self, this._then);

  final OutOfStock _self;
  final $Res Function(OutOfStock) _then;

/// Create a copy of OutOfStock
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? sku = null,Object? available = null,}) {
  return _then(OutOfStock(
sku: null == sku ? _self.sku : sku // ignore: cast_nullable_to_non_nullable
as String,available: null == available ? _self.available : available // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [OutOfStock].
extension OutOfStockPatterns on OutOfStock {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _OutOfStock value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _OutOfStock() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _OutOfStock value)  $default,){
final _that = this;
switch (_that) {
case _OutOfStock():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _OutOfStock value)?  $default,){
final _that = this;
switch (_that) {
case _OutOfStock() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String sku,  int available)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _OutOfStock() when $default != null:
return $default(_that.sku,_that.available);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String sku,  int available)  $default,) {final _that = this;
switch (_that) {
case _OutOfStock():
return $default(_that.sku,_that.available);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String sku,  int available)?  $default,) {final _that = this;
switch (_that) {
case _OutOfStock() when $default != null:
return $default(_that.sku,_that.available);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _OutOfStock extends OutOfStock {
  const _OutOfStock({required this.sku, required this.available}): super._();
  factory _OutOfStock.fromJson(Map<String, dynamic> json) => _$OutOfStockFromJson(json);

@override final  String sku;
@override final  int available;

/// Create a copy of OutOfStock
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$OutOfStockCopyWith<_OutOfStock> get copyWith => __$OutOfStockCopyWithImpl<_OutOfStock>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$OutOfStockToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _OutOfStock&&(identical(other.sku, sku) || other.sku == sku)&&(identical(other.available, available) || other.available == available));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,sku,available);
}

@override
String toString() {
    return 'OutOfStock(sku: $sku, available: $available)';
}


}

/// @nodoc
abstract mixin class _$OutOfStockCopyWith<$Res> implements $OutOfStockCopyWith<$Res> {
  factory _$OutOfStockCopyWith(_OutOfStock value, $Res Function(_OutOfStock) _then) = __$OutOfStockCopyWithImpl;
@override @useResult
$Res call({
 String sku, int available
});




}
/// @nodoc
class __$OutOfStockCopyWithImpl<$Res>
    implements _$OutOfStockCopyWith<$Res> {
  __$OutOfStockCopyWithImpl(this._self, this._then);

  final _OutOfStock _self;
  final $Res Function(_OutOfStock) _then;

/// Create a copy of OutOfStock
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? sku = null,Object? available = null,}) {
  return _then(_OutOfStock(
sku: null == sku ? _self.sku : sku // ignore: cast_nullable_to_non_nullable
as String,available: null == available ? _self.available : available // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

// dart format on
