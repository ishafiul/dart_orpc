// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'shape_module.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
Shape _$ShapeFromJson(
  Map<String, dynamic> json
) {
        switch (json['kind']) {
                  case 'circle':
          return Circle.fromJson(
            json
          );
                case 'rectangle':
          return Rectangle.fromJson(
            json
          );
        
          default:
            throw CheckedFromJsonException(
  json,
  'kind',
  'Shape',
  'Invalid union type "${json['kind']}"!'
);
        }
      
}

/// @nodoc
mixin _$Shape {



  /// Serializes this Shape to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is Shape);
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'Shape()';
}


}

/// @nodoc
class $ShapeCopyWith<$Res>  {
$ShapeCopyWith(Shape _, $Res Function(Shape) __);
}


/// Adds pattern-matching-related methods to [Shape].
extension ShapePatterns on Shape {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( Circle value)?  circle,TResult Function( Rectangle value)?  rectangle,required TResult orElse(),}){
final _that = this;
switch (_that) {
case Circle() when circle != null:
return circle(_that);case Rectangle() when rectangle != null:
return rectangle(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( Circle value)  circle,required TResult Function( Rectangle value)  rectangle,}){
final _that = this;
switch (_that) {
case Circle():
return circle(_that);case Rectangle():
return rectangle(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( Circle value)?  circle,TResult? Function( Rectangle value)?  rectangle,}){
final _that = this;
switch (_that) {
case Circle() when circle != null:
return circle(_that);case Rectangle() when rectangle != null:
return rectangle(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function(@HasMin(0)  double radius)?  circle,TResult Function(@HasMin(0)  double width, @HasMin(0)  double height)?  rectangle,required TResult orElse(),}) {final _that = this;
switch (_that) {
case Circle() when circle != null:
return circle(_that.radius);case Rectangle() when rectangle != null:
return rectangle(_that.width,_that.height);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function(@HasMin(0)  double radius)  circle,required TResult Function(@HasMin(0)  double width, @HasMin(0)  double height)  rectangle,}) {final _that = this;
switch (_that) {
case Circle():
return circle(_that.radius);case Rectangle():
return rectangle(_that.width,_that.height);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function(@HasMin(0)  double radius)?  circle,TResult? Function(@HasMin(0)  double width, @HasMin(0)  double height)?  rectangle,}) {final _that = this;
switch (_that) {
case Circle() when circle != null:
return circle(_that.radius);case Rectangle() when rectangle != null:
return rectangle(_that.width,_that.height);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class Circle implements Shape {
  const Circle({@HasMin(0) required this.radius,  String? $type}): $type = $type ?? 'circle';
  factory Circle.fromJson(Map<String, dynamic> json) => _$CircleFromJson(json);

@HasMin(0) final  double radius;

@JsonKey(name: 'kind')
final String $type;


/// Create a copy of Shape
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CircleCopyWith<Circle> get copyWith => _$CircleCopyWithImpl<Circle>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$CircleToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is Circle&&(identical(other.radius, radius) || other.radius == radius));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,radius);
}

@override
String toString() {
    return 'Shape.circle(radius: $radius)';
}


}

/// @nodoc
abstract mixin class $CircleCopyWith<$Res> implements $ShapeCopyWith<$Res> {
  factory $CircleCopyWith(Circle value, $Res Function(Circle) _then) = _$CircleCopyWithImpl;
@useResult
$Res call({
@HasMin(0) double radius
});




}
/// @nodoc
class _$CircleCopyWithImpl<$Res>
    implements $CircleCopyWith<$Res> {
  _$CircleCopyWithImpl(this._self, this._then);

  final Circle _self;
  final $Res Function(Circle) _then;

/// Create a copy of Shape
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? radius = null,}) {
  return _then(Circle(
radius: null == radius ? _self.radius : radius // ignore: cast_nullable_to_non_nullable
as double,
  ));
}


}

/// @nodoc
@JsonSerializable()

class Rectangle implements Shape {
  const Rectangle({@HasMin(0) required this.width, @HasMin(0) required this.height,  String? $type}): $type = $type ?? 'rectangle';
  factory Rectangle.fromJson(Map<String, dynamic> json) => _$RectangleFromJson(json);

@HasMin(0) final  double width;
@HasMin(0) final  double height;

@JsonKey(name: 'kind')
final String $type;


/// Create a copy of Shape
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$RectangleCopyWith<Rectangle> get copyWith => _$RectangleCopyWithImpl<Rectangle>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$RectangleToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is Rectangle&&(identical(other.width, width) || other.width == width)&&(identical(other.height, height) || other.height == height));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,width,height);
}

@override
String toString() {
    return 'Shape.rectangle(width: $width, height: $height)';
}


}

/// @nodoc
abstract mixin class $RectangleCopyWith<$Res> implements $ShapeCopyWith<$Res> {
  factory $RectangleCopyWith(Rectangle value, $Res Function(Rectangle) _then) = _$RectangleCopyWithImpl;
@useResult
$Res call({
@HasMin(0) double width,@HasMin(0) double height
});




}
/// @nodoc
class _$RectangleCopyWithImpl<$Res>
    implements $RectangleCopyWith<$Res> {
  _$RectangleCopyWithImpl(this._self, this._then);

  final Rectangle _self;
  final $Res Function(Rectangle) _then;

/// Create a copy of Shape
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? width = null,Object? height = null,}) {
  return _then(Rectangle(
width: null == width ? _self.width : width // ignore: cast_nullable_to_non_nullable
as double,height: null == height ? _self.height : height // ignore: cast_nullable_to_non_nullable
as double,
  ));
}


}

// dart format on
