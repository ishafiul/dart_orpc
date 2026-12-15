// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'todo_dtos.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$CreateTodoDto {

@HasMin(1) String get title;
/// Create a copy of CreateTodoDto
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CreateTodoDtoCopyWith<CreateTodoDto> get copyWith => _$CreateTodoDtoCopyWithImpl<CreateTodoDto>(this as CreateTodoDto, _$identity);

  /// Serializes this CreateTodoDto to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as CreateTodoDto;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CreateTodoDto&&(identical(other.title, _this.title) || other.title == _this.title));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as CreateTodoDto;
  return Object.hash(runtimeType,_this.title);
}

@override
String toString() {
  final _this = this as CreateTodoDto;
  return 'CreateTodoDto(title: ${_this.title})';
}


}

/// @nodoc
abstract mixin class $CreateTodoDtoCopyWith<$Res>  {
  factory $CreateTodoDtoCopyWith(CreateTodoDto value, $Res Function(CreateTodoDto) _then) = _$CreateTodoDtoCopyWithImpl;
@useResult
$Res call({
@HasMin(1) String title
});




}
/// @nodoc
class _$CreateTodoDtoCopyWithImpl<$Res>
    implements $CreateTodoDtoCopyWith<$Res> {
  _$CreateTodoDtoCopyWithImpl(this._self, this._then);

  final CreateTodoDto _self;
  final $Res Function(CreateTodoDto) _then;

/// Create a copy of CreateTodoDto
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? title = null,}) {
  return _then(CreateTodoDto(
title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [CreateTodoDto].
extension CreateTodoDtoPatterns on CreateTodoDto {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _CreateTodoDto value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _CreateTodoDto() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _CreateTodoDto value)  $default,){
final _that = this;
switch (_that) {
case _CreateTodoDto():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _CreateTodoDto value)?  $default,){
final _that = this;
switch (_that) {
case _CreateTodoDto() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@HasMin(1)  String title)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _CreateTodoDto() when $default != null:
return $default(_that.title);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@HasMin(1)  String title)  $default,) {final _that = this;
switch (_that) {
case _CreateTodoDto():
return $default(_that.title);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@HasMin(1)  String title)?  $default,) {final _that = this;
switch (_that) {
case _CreateTodoDto() when $default != null:
return $default(_that.title);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _CreateTodoDto implements CreateTodoDto {
  const _CreateTodoDto({@HasMin(1) required this.title});
  factory _CreateTodoDto.fromJson(Map<String, dynamic> json) => _$CreateTodoDtoFromJson(json);

@override@HasMin(1) final  String title;

/// Create a copy of CreateTodoDto
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$CreateTodoDtoCopyWith<_CreateTodoDto> get copyWith => __$CreateTodoDtoCopyWithImpl<_CreateTodoDto>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$CreateTodoDtoToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _CreateTodoDto&&(identical(other.title, title) || other.title == title));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,title);
}

@override
String toString() {
    return 'CreateTodoDto(title: $title)';
}


}

/// @nodoc
abstract mixin class _$CreateTodoDtoCopyWith<$Res> implements $CreateTodoDtoCopyWith<$Res> {
  factory _$CreateTodoDtoCopyWith(_CreateTodoDto value, $Res Function(_CreateTodoDto) _then) = __$CreateTodoDtoCopyWithImpl;
@override @useResult
$Res call({
@HasMin(1) String title
});




}
/// @nodoc
class __$CreateTodoDtoCopyWithImpl<$Res>
    implements _$CreateTodoDtoCopyWith<$Res> {
  __$CreateTodoDtoCopyWithImpl(this._self, this._then);

  final _CreateTodoDto _self;
  final $Res Function(_CreateTodoDto) _then;

/// Create a copy of CreateTodoDto
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? title = null,}) {
  return _then(_CreateTodoDto(
title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}


/// @nodoc
mixin _$SearchTodosDto {

 String get text;
/// Create a copy of SearchTodosDto
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SearchTodosDtoCopyWith<SearchTodosDto> get copyWith => _$SearchTodosDtoCopyWithImpl<SearchTodosDto>(this as SearchTodosDto, _$identity);

  /// Serializes this SearchTodosDto to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as SearchTodosDto;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SearchTodosDto&&(identical(other.text, _this.text) || other.text == _this.text));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as SearchTodosDto;
  return Object.hash(runtimeType,_this.text);
}

@override
String toString() {
  final _this = this as SearchTodosDto;
  return 'SearchTodosDto(text: ${_this.text})';
}


}

/// @nodoc
abstract mixin class $SearchTodosDtoCopyWith<$Res>  {
  factory $SearchTodosDtoCopyWith(SearchTodosDto value, $Res Function(SearchTodosDto) _then) = _$SearchTodosDtoCopyWithImpl;
@useResult
$Res call({
 String text
});




}
/// @nodoc
class _$SearchTodosDtoCopyWithImpl<$Res>
    implements $SearchTodosDtoCopyWith<$Res> {
  _$SearchTodosDtoCopyWithImpl(this._self, this._then);

  final SearchTodosDto _self;
  final $Res Function(SearchTodosDto) _then;

/// Create a copy of SearchTodosDto
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? text = null,}) {
  return _then(SearchTodosDto(
text: null == text ? _self.text : text // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [SearchTodosDto].
extension SearchTodosDtoPatterns on SearchTodosDto {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _SearchTodosDto value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _SearchTodosDto() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _SearchTodosDto value)  $default,){
final _that = this;
switch (_that) {
case _SearchTodosDto():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _SearchTodosDto value)?  $default,){
final _that = this;
switch (_that) {
case _SearchTodosDto() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String text)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _SearchTodosDto() when $default != null:
return $default(_that.text);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String text)  $default,) {final _that = this;
switch (_that) {
case _SearchTodosDto():
return $default(_that.text);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String text)?  $default,) {final _that = this;
switch (_that) {
case _SearchTodosDto() when $default != null:
return $default(_that.text);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _SearchTodosDto implements SearchTodosDto {
  const _SearchTodosDto({required this.text});
  factory _SearchTodosDto.fromJson(Map<String, dynamic> json) => _$SearchTodosDtoFromJson(json);

@override final  String text;

/// Create a copy of SearchTodosDto
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$SearchTodosDtoCopyWith<_SearchTodosDto> get copyWith => __$SearchTodosDtoCopyWithImpl<_SearchTodosDto>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$SearchTodosDtoToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _SearchTodosDto&&(identical(other.text, text) || other.text == text));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,text);
}

@override
String toString() {
    return 'SearchTodosDto(text: $text)';
}


}

/// @nodoc
abstract mixin class _$SearchTodosDtoCopyWith<$Res> implements $SearchTodosDtoCopyWith<$Res> {
  factory _$SearchTodosDtoCopyWith(_SearchTodosDto value, $Res Function(_SearchTodosDto) _then) = __$SearchTodosDtoCopyWithImpl;
@override @useResult
$Res call({
 String text
});




}
/// @nodoc
class __$SearchTodosDtoCopyWithImpl<$Res>
    implements _$SearchTodosDtoCopyWith<$Res> {
  __$SearchTodosDtoCopyWithImpl(this._self, this._then);

  final _SearchTodosDto _self;
  final $Res Function(_SearchTodosDto) _then;

/// Create a copy of SearchTodosDto
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? text = null,}) {
  return _then(_SearchTodosDto(
text: null == text ? _self.text : text // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}


/// @nodoc
mixin _$TodoPageQueryDto {

 String? get cursor;@HasMin(1)@HasMax(100) int get limit;
/// Create a copy of TodoPageQueryDto
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TodoPageQueryDtoCopyWith<TodoPageQueryDto> get copyWith => _$TodoPageQueryDtoCopyWithImpl<TodoPageQueryDto>(this as TodoPageQueryDto, _$identity);

  /// Serializes this TodoPageQueryDto to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as TodoPageQueryDto;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TodoPageQueryDto&&(identical(other.cursor, _this.cursor) || other.cursor == _this.cursor)&&(identical(other.limit, _this.limit) || other.limit == _this.limit));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as TodoPageQueryDto;
  return Object.hash(runtimeType,_this.cursor,_this.limit);
}

@override
String toString() {
  final _this = this as TodoPageQueryDto;
  return 'TodoPageQueryDto(cursor: ${_this.cursor}, limit: ${_this.limit})';
}


}

/// @nodoc
abstract mixin class $TodoPageQueryDtoCopyWith<$Res>  {
  factory $TodoPageQueryDtoCopyWith(TodoPageQueryDto value, $Res Function(TodoPageQueryDto) _then) = _$TodoPageQueryDtoCopyWithImpl;
@useResult
$Res call({
 String? cursor,@HasMin(1)@HasMax(100) int limit
});




}
/// @nodoc
class _$TodoPageQueryDtoCopyWithImpl<$Res>
    implements $TodoPageQueryDtoCopyWith<$Res> {
  _$TodoPageQueryDtoCopyWithImpl(this._self, this._then);

  final TodoPageQueryDto _self;
  final $Res Function(TodoPageQueryDto) _then;

/// Create a copy of TodoPageQueryDto
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? cursor = freezed,Object? limit = null,}) {
  return _then(TodoPageQueryDto(
cursor: freezed == cursor ? _self.cursor : cursor // ignore: cast_nullable_to_non_nullable
as String?,limit: null == limit ? _self.limit : limit // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [TodoPageQueryDto].
extension TodoPageQueryDtoPatterns on TodoPageQueryDto {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _TodoPageQueryDto value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _TodoPageQueryDto() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _TodoPageQueryDto value)  $default,){
final _that = this;
switch (_that) {
case _TodoPageQueryDto():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _TodoPageQueryDto value)?  $default,){
final _that = this;
switch (_that) {
case _TodoPageQueryDto() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String? cursor, @HasMin(1)@HasMax(100)  int limit)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _TodoPageQueryDto() when $default != null:
return $default(_that.cursor,_that.limit);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String? cursor, @HasMin(1)@HasMax(100)  int limit)  $default,) {final _that = this;
switch (_that) {
case _TodoPageQueryDto():
return $default(_that.cursor,_that.limit);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String? cursor, @HasMin(1)@HasMax(100)  int limit)?  $default,) {final _that = this;
switch (_that) {
case _TodoPageQueryDto() when $default != null:
return $default(_that.cursor,_that.limit);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _TodoPageQueryDto implements TodoPageQueryDto {
  const _TodoPageQueryDto({this.cursor, @HasMin(1)@HasMax(100) this.limit = 20});
  factory _TodoPageQueryDto.fromJson(Map<String, dynamic> json) => _$TodoPageQueryDtoFromJson(json);

@override final  String? cursor;
@override@JsonKey()@HasMin(1)@HasMax(100) final  int limit;

/// Create a copy of TodoPageQueryDto
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$TodoPageQueryDtoCopyWith<_TodoPageQueryDto> get copyWith => __$TodoPageQueryDtoCopyWithImpl<_TodoPageQueryDto>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$TodoPageQueryDtoToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _TodoPageQueryDto&&(identical(other.cursor, cursor) || other.cursor == cursor)&&(identical(other.limit, limit) || other.limit == limit));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,cursor,limit);
}

@override
String toString() {
    return 'TodoPageQueryDto(cursor: $cursor, limit: $limit)';
}


}

/// @nodoc
abstract mixin class _$TodoPageQueryDtoCopyWith<$Res> implements $TodoPageQueryDtoCopyWith<$Res> {
  factory _$TodoPageQueryDtoCopyWith(_TodoPageQueryDto value, $Res Function(_TodoPageQueryDto) _then) = __$TodoPageQueryDtoCopyWithImpl;
@override @useResult
$Res call({
 String? cursor,@HasMin(1)@HasMax(100) int limit
});




}
/// @nodoc
class __$TodoPageQueryDtoCopyWithImpl<$Res>
    implements _$TodoPageQueryDtoCopyWith<$Res> {
  __$TodoPageQueryDtoCopyWithImpl(this._self, this._then);

  final _TodoPageQueryDto _self;
  final $Res Function(_TodoPageQueryDto) _then;

/// Create a copy of TodoPageQueryDto
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? cursor = freezed,Object? limit = null,}) {
  return _then(_TodoPageQueryDto(
cursor: freezed == cursor ? _self.cursor : cursor // ignore: cast_nullable_to_non_nullable
as String?,limit: null == limit ? _self.limit : limit // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}


/// @nodoc
mixin _$AttachTodoFileDto {

@FromPath() int get id;@FileLimits(maxBytes: 512 * 1024, contentTypes: ['image/*', 'application/pdf', 'text/plain']) RpcFile get file;
/// Create a copy of AttachTodoFileDto
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$AttachTodoFileDtoCopyWith<AttachTodoFileDto> get copyWith => _$AttachTodoFileDtoCopyWithImpl<AttachTodoFileDto>(this as AttachTodoFileDto, _$identity);

  /// Serializes this AttachTodoFileDto to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as AttachTodoFileDto;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AttachTodoFileDto&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.file, _this.file) || other.file == _this.file));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as AttachTodoFileDto;
  return Object.hash(runtimeType,_this.id,_this.file);
}

@override
String toString() {
  final _this = this as AttachTodoFileDto;
  return 'AttachTodoFileDto(id: ${_this.id}, file: ${_this.file})';
}


}

/// @nodoc
abstract mixin class $AttachTodoFileDtoCopyWith<$Res>  {
  factory $AttachTodoFileDtoCopyWith(AttachTodoFileDto value, $Res Function(AttachTodoFileDto) _then) = _$AttachTodoFileDtoCopyWithImpl;
@useResult
$Res call({
@FromPath() int id,@FileLimits(maxBytes: 512 * 1024, contentTypes: ['image/*', 'application/pdf', 'text/plain']) RpcFile file
});




}
/// @nodoc
class _$AttachTodoFileDtoCopyWithImpl<$Res>
    implements $AttachTodoFileDtoCopyWith<$Res> {
  _$AttachTodoFileDtoCopyWithImpl(this._self, this._then);

  final AttachTodoFileDto _self;
  final $Res Function(AttachTodoFileDto) _then;

/// Create a copy of AttachTodoFileDto
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? file = null,}) {
  return _then(AttachTodoFileDto(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as int,file: null == file ? _self.file : file // ignore: cast_nullable_to_non_nullable
as RpcFile,
  ));
}

}


/// Adds pattern-matching-related methods to [AttachTodoFileDto].
extension AttachTodoFileDtoPatterns on AttachTodoFileDto {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _AttachTodoFileDto value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _AttachTodoFileDto() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _AttachTodoFileDto value)  $default,){
final _that = this;
switch (_that) {
case _AttachTodoFileDto():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _AttachTodoFileDto value)?  $default,){
final _that = this;
switch (_that) {
case _AttachTodoFileDto() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@FromPath()  int id, @FileLimits(maxBytes: 512 * 1024, contentTypes: ['image/*', 'application/pdf', 'text/plain'])  RpcFile file)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _AttachTodoFileDto() when $default != null:
return $default(_that.id,_that.file);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@FromPath()  int id, @FileLimits(maxBytes: 512 * 1024, contentTypes: ['image/*', 'application/pdf', 'text/plain'])  RpcFile file)  $default,) {final _that = this;
switch (_that) {
case _AttachTodoFileDto():
return $default(_that.id,_that.file);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@FromPath()  int id, @FileLimits(maxBytes: 512 * 1024, contentTypes: ['image/*', 'application/pdf', 'text/plain'])  RpcFile file)?  $default,) {final _that = this;
switch (_that) {
case _AttachTodoFileDto() when $default != null:
return $default(_that.id,_that.file);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _AttachTodoFileDto implements AttachTodoFileDto {
  const _AttachTodoFileDto({@FromPath() required this.id, @FileLimits(maxBytes: 512 * 1024, contentTypes: ['image/*', 'application/pdf', 'text/plain']) required this.file});
  factory _AttachTodoFileDto.fromJson(Map<String, dynamic> json) => _$AttachTodoFileDtoFromJson(json);

@override@FromPath() final  int id;
@override@FileLimits(maxBytes: 512 * 1024, contentTypes: ['image/*', 'application/pdf', 'text/plain']) final  RpcFile file;

/// Create a copy of AttachTodoFileDto
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$AttachTodoFileDtoCopyWith<_AttachTodoFileDto> get copyWith => __$AttachTodoFileDtoCopyWithImpl<_AttachTodoFileDto>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$AttachTodoFileDtoToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _AttachTodoFileDto&&(identical(other.id, id) || other.id == id)&&(identical(other.file, file) || other.file == file));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,file);
}

@override
String toString() {
    return 'AttachTodoFileDto(id: $id, file: $file)';
}


}

/// @nodoc
abstract mixin class _$AttachTodoFileDtoCopyWith<$Res> implements $AttachTodoFileDtoCopyWith<$Res> {
  factory _$AttachTodoFileDtoCopyWith(_AttachTodoFileDto value, $Res Function(_AttachTodoFileDto) _then) = __$AttachTodoFileDtoCopyWithImpl;
@override @useResult
$Res call({
@FromPath() int id,@FileLimits(maxBytes: 512 * 1024, contentTypes: ['image/*', 'application/pdf', 'text/plain']) RpcFile file
});




}
/// @nodoc
class __$AttachTodoFileDtoCopyWithImpl<$Res>
    implements _$AttachTodoFileDtoCopyWith<$Res> {
  __$AttachTodoFileDtoCopyWithImpl(this._self, this._then);

  final _AttachTodoFileDto _self;
  final $Res Function(_AttachTodoFileDto) _then;

/// Create a copy of AttachTodoFileDto
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? file = null,}) {
  return _then(_AttachTodoFileDto(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as int,file: null == file ? _self.file : file // ignore: cast_nullable_to_non_nullable
as RpcFile,
  ));
}


}


/// @nodoc
mixin _$TodoAttachmentResponseDto {

 int get todoId; String get filename; String get contentType; int get size;
/// Create a copy of TodoAttachmentResponseDto
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TodoAttachmentResponseDtoCopyWith<TodoAttachmentResponseDto> get copyWith => _$TodoAttachmentResponseDtoCopyWithImpl<TodoAttachmentResponseDto>(this as TodoAttachmentResponseDto, _$identity);

  /// Serializes this TodoAttachmentResponseDto to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as TodoAttachmentResponseDto;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TodoAttachmentResponseDto&&(identical(other.todoId, _this.todoId) || other.todoId == _this.todoId)&&(identical(other.filename, _this.filename) || other.filename == _this.filename)&&(identical(other.contentType, _this.contentType) || other.contentType == _this.contentType)&&(identical(other.size, _this.size) || other.size == _this.size));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as TodoAttachmentResponseDto;
  return Object.hash(runtimeType,_this.todoId,_this.filename,_this.contentType,_this.size);
}

@override
String toString() {
  final _this = this as TodoAttachmentResponseDto;
  return 'TodoAttachmentResponseDto(todoId: ${_this.todoId}, filename: ${_this.filename}, contentType: ${_this.contentType}, size: ${_this.size})';
}


}

/// @nodoc
abstract mixin class $TodoAttachmentResponseDtoCopyWith<$Res>  {
  factory $TodoAttachmentResponseDtoCopyWith(TodoAttachmentResponseDto value, $Res Function(TodoAttachmentResponseDto) _then) = _$TodoAttachmentResponseDtoCopyWithImpl;
@useResult
$Res call({
 int todoId, String filename, String contentType, int size
});




}
/// @nodoc
class _$TodoAttachmentResponseDtoCopyWithImpl<$Res>
    implements $TodoAttachmentResponseDtoCopyWith<$Res> {
  _$TodoAttachmentResponseDtoCopyWithImpl(this._self, this._then);

  final TodoAttachmentResponseDto _self;
  final $Res Function(TodoAttachmentResponseDto) _then;

/// Create a copy of TodoAttachmentResponseDto
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? todoId = null,Object? filename = null,Object? contentType = null,Object? size = null,}) {
  return _then(TodoAttachmentResponseDto(
todoId: null == todoId ? _self.todoId : todoId // ignore: cast_nullable_to_non_nullable
as int,filename: null == filename ? _self.filename : filename // ignore: cast_nullable_to_non_nullable
as String,contentType: null == contentType ? _self.contentType : contentType // ignore: cast_nullable_to_non_nullable
as String,size: null == size ? _self.size : size // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [TodoAttachmentResponseDto].
extension TodoAttachmentResponseDtoPatterns on TodoAttachmentResponseDto {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _TodoAttachmentResponseDto value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _TodoAttachmentResponseDto() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _TodoAttachmentResponseDto value)  $default,){
final _that = this;
switch (_that) {
case _TodoAttachmentResponseDto():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _TodoAttachmentResponseDto value)?  $default,){
final _that = this;
switch (_that) {
case _TodoAttachmentResponseDto() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int todoId,  String filename,  String contentType,  int size)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _TodoAttachmentResponseDto() when $default != null:
return $default(_that.todoId,_that.filename,_that.contentType,_that.size);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int todoId,  String filename,  String contentType,  int size)  $default,) {final _that = this;
switch (_that) {
case _TodoAttachmentResponseDto():
return $default(_that.todoId,_that.filename,_that.contentType,_that.size);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int todoId,  String filename,  String contentType,  int size)?  $default,) {final _that = this;
switch (_that) {
case _TodoAttachmentResponseDto() when $default != null:
return $default(_that.todoId,_that.filename,_that.contentType,_that.size);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _TodoAttachmentResponseDto implements TodoAttachmentResponseDto {
  const _TodoAttachmentResponseDto({required this.todoId, required this.filename, required this.contentType, required this.size});
  factory _TodoAttachmentResponseDto.fromJson(Map<String, dynamic> json) => _$TodoAttachmentResponseDtoFromJson(json);

@override final  int todoId;
@override final  String filename;
@override final  String contentType;
@override final  int size;

/// Create a copy of TodoAttachmentResponseDto
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$TodoAttachmentResponseDtoCopyWith<_TodoAttachmentResponseDto> get copyWith => __$TodoAttachmentResponseDtoCopyWithImpl<_TodoAttachmentResponseDto>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$TodoAttachmentResponseDtoToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _TodoAttachmentResponseDto&&(identical(other.todoId, todoId) || other.todoId == todoId)&&(identical(other.filename, filename) || other.filename == filename)&&(identical(other.contentType, contentType) || other.contentType == contentType)&&(identical(other.size, size) || other.size == size));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,todoId,filename,contentType,size);
}

@override
String toString() {
    return 'TodoAttachmentResponseDto(todoId: $todoId, filename: $filename, contentType: $contentType, size: $size)';
}


}

/// @nodoc
abstract mixin class _$TodoAttachmentResponseDtoCopyWith<$Res> implements $TodoAttachmentResponseDtoCopyWith<$Res> {
  factory _$TodoAttachmentResponseDtoCopyWith(_TodoAttachmentResponseDto value, $Res Function(_TodoAttachmentResponseDto) _then) = __$TodoAttachmentResponseDtoCopyWithImpl;
@override @useResult
$Res call({
 int todoId, String filename, String contentType, int size
});




}
/// @nodoc
class __$TodoAttachmentResponseDtoCopyWithImpl<$Res>
    implements _$TodoAttachmentResponseDtoCopyWith<$Res> {
  __$TodoAttachmentResponseDtoCopyWithImpl(this._self, this._then);

  final _TodoAttachmentResponseDto _self;
  final $Res Function(_TodoAttachmentResponseDto) _then;

/// Create a copy of TodoAttachmentResponseDto
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? todoId = null,Object? filename = null,Object? contentType = null,Object? size = null,}) {
  return _then(_TodoAttachmentResponseDto(
todoId: null == todoId ? _self.todoId : todoId // ignore: cast_nullable_to_non_nullable
as int,filename: null == filename ? _self.filename : filename // ignore: cast_nullable_to_non_nullable
as String,contentType: null == contentType ? _self.contentType : contentType // ignore: cast_nullable_to_non_nullable
as String,size: null == size ? _self.size : size // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}


/// @nodoc
mixin _$GetTodoDto {

@FromPath() int get id;
/// Create a copy of GetTodoDto
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$GetTodoDtoCopyWith<GetTodoDto> get copyWith => _$GetTodoDtoCopyWithImpl<GetTodoDto>(this as GetTodoDto, _$identity);

  /// Serializes this GetTodoDto to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as GetTodoDto;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is GetTodoDto&&(identical(other.id, _this.id) || other.id == _this.id));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as GetTodoDto;
  return Object.hash(runtimeType,_this.id);
}

@override
String toString() {
  final _this = this as GetTodoDto;
  return 'GetTodoDto(id: ${_this.id})';
}


}

/// @nodoc
abstract mixin class $GetTodoDtoCopyWith<$Res>  {
  factory $GetTodoDtoCopyWith(GetTodoDto value, $Res Function(GetTodoDto) _then) = _$GetTodoDtoCopyWithImpl;
@useResult
$Res call({
@FromPath() int id
});




}
/// @nodoc
class _$GetTodoDtoCopyWithImpl<$Res>
    implements $GetTodoDtoCopyWith<$Res> {
  _$GetTodoDtoCopyWithImpl(this._self, this._then);

  final GetTodoDto _self;
  final $Res Function(GetTodoDto) _then;

/// Create a copy of GetTodoDto
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,}) {
  return _then(GetTodoDto(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [GetTodoDto].
extension GetTodoDtoPatterns on GetTodoDto {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _GetTodoDto value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _GetTodoDto() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _GetTodoDto value)  $default,){
final _that = this;
switch (_that) {
case _GetTodoDto():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _GetTodoDto value)?  $default,){
final _that = this;
switch (_that) {
case _GetTodoDto() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@FromPath()  int id)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _GetTodoDto() when $default != null:
return $default(_that.id);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@FromPath()  int id)  $default,) {final _that = this;
switch (_that) {
case _GetTodoDto():
return $default(_that.id);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@FromPath()  int id)?  $default,) {final _that = this;
switch (_that) {
case _GetTodoDto() when $default != null:
return $default(_that.id);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _GetTodoDto implements GetTodoDto {
  const _GetTodoDto({@FromPath() required this.id});
  factory _GetTodoDto.fromJson(Map<String, dynamic> json) => _$GetTodoDtoFromJson(json);

@override@FromPath() final  int id;

/// Create a copy of GetTodoDto
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$GetTodoDtoCopyWith<_GetTodoDto> get copyWith => __$GetTodoDtoCopyWithImpl<_GetTodoDto>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$GetTodoDtoToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _GetTodoDto&&(identical(other.id, id) || other.id == id));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id);
}

@override
String toString() {
    return 'GetTodoDto(id: $id)';
}


}

/// @nodoc
abstract mixin class _$GetTodoDtoCopyWith<$Res> implements $GetTodoDtoCopyWith<$Res> {
  factory _$GetTodoDtoCopyWith(_GetTodoDto value, $Res Function(_GetTodoDto) _then) = __$GetTodoDtoCopyWithImpl;
@override @useResult
$Res call({
@FromPath() int id
});




}
/// @nodoc
class __$GetTodoDtoCopyWithImpl<$Res>
    implements _$GetTodoDtoCopyWith<$Res> {
  __$GetTodoDtoCopyWithImpl(this._self, this._then);

  final _GetTodoDto _self;
  final $Res Function(_GetTodoDto) _then;

/// Create a copy of GetTodoDto
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,}) {
  return _then(_GetTodoDto(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}


/// @nodoc
mixin _$UpdateTodoDto {

@FromPath() int get id;@JsonKey(includeIfNull: false) String? get title;@JsonKey(includeIfNull: false) bool? get completed;
/// Create a copy of UpdateTodoDto
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$UpdateTodoDtoCopyWith<UpdateTodoDto> get copyWith => _$UpdateTodoDtoCopyWithImpl<UpdateTodoDto>(this as UpdateTodoDto, _$identity);

  /// Serializes this UpdateTodoDto to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as UpdateTodoDto;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is UpdateTodoDto&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.title, _this.title) || other.title == _this.title)&&(identical(other.completed, _this.completed) || other.completed == _this.completed));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as UpdateTodoDto;
  return Object.hash(runtimeType,_this.id,_this.title,_this.completed);
}

@override
String toString() {
  final _this = this as UpdateTodoDto;
  return 'UpdateTodoDto(id: ${_this.id}, title: ${_this.title}, completed: ${_this.completed})';
}


}

/// @nodoc
abstract mixin class $UpdateTodoDtoCopyWith<$Res>  {
  factory $UpdateTodoDtoCopyWith(UpdateTodoDto value, $Res Function(UpdateTodoDto) _then) = _$UpdateTodoDtoCopyWithImpl;
@useResult
$Res call({
@FromPath() int id,@JsonKey(includeIfNull: false) String? title,@JsonKey(includeIfNull: false) bool? completed
});




}
/// @nodoc
class _$UpdateTodoDtoCopyWithImpl<$Res>
    implements $UpdateTodoDtoCopyWith<$Res> {
  _$UpdateTodoDtoCopyWithImpl(this._self, this._then);

  final UpdateTodoDto _self;
  final $Res Function(UpdateTodoDto) _then;

/// Create a copy of UpdateTodoDto
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? title = freezed,Object? completed = freezed,}) {
  return _then(UpdateTodoDto(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as int,title: freezed == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String?,completed: freezed == completed ? _self.completed : completed // ignore: cast_nullable_to_non_nullable
as bool?,
  ));
}

}


/// Adds pattern-matching-related methods to [UpdateTodoDto].
extension UpdateTodoDtoPatterns on UpdateTodoDto {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _UpdateTodoDto value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _UpdateTodoDto() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _UpdateTodoDto value)  $default,){
final _that = this;
switch (_that) {
case _UpdateTodoDto():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _UpdateTodoDto value)?  $default,){
final _that = this;
switch (_that) {
case _UpdateTodoDto() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@FromPath()  int id, @JsonKey(includeIfNull: false)  String? title, @JsonKey(includeIfNull: false)  bool? completed)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _UpdateTodoDto() when $default != null:
return $default(_that.id,_that.title,_that.completed);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@FromPath()  int id, @JsonKey(includeIfNull: false)  String? title, @JsonKey(includeIfNull: false)  bool? completed)  $default,) {final _that = this;
switch (_that) {
case _UpdateTodoDto():
return $default(_that.id,_that.title,_that.completed);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@FromPath()  int id, @JsonKey(includeIfNull: false)  String? title, @JsonKey(includeIfNull: false)  bool? completed)?  $default,) {final _that = this;
switch (_that) {
case _UpdateTodoDto() when $default != null:
return $default(_that.id,_that.title,_that.completed);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _UpdateTodoDto implements UpdateTodoDto {
  const _UpdateTodoDto({@FromPath() required this.id, @JsonKey(includeIfNull: false) this.title, @JsonKey(includeIfNull: false) this.completed});
  factory _UpdateTodoDto.fromJson(Map<String, dynamic> json) => _$UpdateTodoDtoFromJson(json);

@override@FromPath() final  int id;
@override@JsonKey(includeIfNull: false) final  String? title;
@override@JsonKey(includeIfNull: false) final  bool? completed;

/// Create a copy of UpdateTodoDto
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$UpdateTodoDtoCopyWith<_UpdateTodoDto> get copyWith => __$UpdateTodoDtoCopyWithImpl<_UpdateTodoDto>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$UpdateTodoDtoToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _UpdateTodoDto&&(identical(other.id, id) || other.id == id)&&(identical(other.title, title) || other.title == title)&&(identical(other.completed, completed) || other.completed == completed));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,title,completed);
}

@override
String toString() {
    return 'UpdateTodoDto(id: $id, title: $title, completed: $completed)';
}


}

/// @nodoc
abstract mixin class _$UpdateTodoDtoCopyWith<$Res> implements $UpdateTodoDtoCopyWith<$Res> {
  factory _$UpdateTodoDtoCopyWith(_UpdateTodoDto value, $Res Function(_UpdateTodoDto) _then) = __$UpdateTodoDtoCopyWithImpl;
@override @useResult
$Res call({
@FromPath() int id,@JsonKey(includeIfNull: false) String? title,@JsonKey(includeIfNull: false) bool? completed
});




}
/// @nodoc
class __$UpdateTodoDtoCopyWithImpl<$Res>
    implements _$UpdateTodoDtoCopyWith<$Res> {
  __$UpdateTodoDtoCopyWithImpl(this._self, this._then);

  final _UpdateTodoDto _self;
  final $Res Function(_UpdateTodoDto) _then;

/// Create a copy of UpdateTodoDto
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? title = freezed,Object? completed = freezed,}) {
  return _then(_UpdateTodoDto(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as int,title: freezed == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String?,completed: freezed == completed ? _self.completed : completed // ignore: cast_nullable_to_non_nullable
as bool?,
  ));
}


}


/// @nodoc
mixin _$TodoMetadataDto {

 String get priority; List<String> get tags;
/// Create a copy of TodoMetadataDto
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TodoMetadataDtoCopyWith<TodoMetadataDto> get copyWith => _$TodoMetadataDtoCopyWithImpl<TodoMetadataDto>(this as TodoMetadataDto, _$identity);

  /// Serializes this TodoMetadataDto to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as TodoMetadataDto;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TodoMetadataDto&&(identical(other.priority, _this.priority) || other.priority == _this.priority)&&const DeepCollectionEquality().equals(other.tags, _this.tags));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as TodoMetadataDto;
  return Object.hash(runtimeType,_this.priority,const DeepCollectionEquality().hash(_this.tags));
}

@override
String toString() {
  final _this = this as TodoMetadataDto;
  return 'TodoMetadataDto(priority: ${_this.priority}, tags: ${_this.tags})';
}


}

/// @nodoc
abstract mixin class $TodoMetadataDtoCopyWith<$Res>  {
  factory $TodoMetadataDtoCopyWith(TodoMetadataDto value, $Res Function(TodoMetadataDto) _then) = _$TodoMetadataDtoCopyWithImpl;
@useResult
$Res call({
 String priority, List<String> tags
});




}
/// @nodoc
class _$TodoMetadataDtoCopyWithImpl<$Res>
    implements $TodoMetadataDtoCopyWith<$Res> {
  _$TodoMetadataDtoCopyWithImpl(this._self, this._then);

  final TodoMetadataDto _self;
  final $Res Function(TodoMetadataDto) _then;

/// Create a copy of TodoMetadataDto
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? priority = null,Object? tags = null,}) {
  return _then(TodoMetadataDto(
priority: null == priority ? _self.priority : priority // ignore: cast_nullable_to_non_nullable
as String,tags: null == tags ? _self.tags : tags // ignore: cast_nullable_to_non_nullable
as List<String>,
  ));
}

}


/// Adds pattern-matching-related methods to [TodoMetadataDto].
extension TodoMetadataDtoPatterns on TodoMetadataDto {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _TodoMetadataDto value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _TodoMetadataDto() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _TodoMetadataDto value)  $default,){
final _that = this;
switch (_that) {
case _TodoMetadataDto():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _TodoMetadataDto value)?  $default,){
final _that = this;
switch (_that) {
case _TodoMetadataDto() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String priority,  List<String> tags)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _TodoMetadataDto() when $default != null:
return $default(_that.priority,_that.tags);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String priority,  List<String> tags)  $default,) {final _that = this;
switch (_that) {
case _TodoMetadataDto():
return $default(_that.priority,_that.tags);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String priority,  List<String> tags)?  $default,) {final _that = this;
switch (_that) {
case _TodoMetadataDto() when $default != null:
return $default(_that.priority,_that.tags);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _TodoMetadataDto implements TodoMetadataDto {
  const _TodoMetadataDto({required this.priority, required  List<String> tags}): _tags = tags;
  factory _TodoMetadataDto.fromJson(Map<String, dynamic> json) => _$TodoMetadataDtoFromJson(json);

@override final  String priority;
 final  List<String> _tags;
@override List<String> get tags {
  if (_tags is EqualUnmodifiableListView) return _tags;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_tags);
}


/// Create a copy of TodoMetadataDto
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$TodoMetadataDtoCopyWith<_TodoMetadataDto> get copyWith => __$TodoMetadataDtoCopyWithImpl<_TodoMetadataDto>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$TodoMetadataDtoToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _TodoMetadataDto&&(identical(other.priority, priority) || other.priority == priority)&&const DeepCollectionEquality().equals(other.tags, _tags));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,priority,const DeepCollectionEquality().hash(_tags));
}

@override
String toString() {
    return 'TodoMetadataDto(priority: $priority, tags: $tags)';
}


}

/// @nodoc
abstract mixin class _$TodoMetadataDtoCopyWith<$Res> implements $TodoMetadataDtoCopyWith<$Res> {
  factory _$TodoMetadataDtoCopyWith(_TodoMetadataDto value, $Res Function(_TodoMetadataDto) _then) = __$TodoMetadataDtoCopyWithImpl;
@override @useResult
$Res call({
 String priority, List<String> tags
});




}
/// @nodoc
class __$TodoMetadataDtoCopyWithImpl<$Res>
    implements _$TodoMetadataDtoCopyWith<$Res> {
  __$TodoMetadataDtoCopyWithImpl(this._self, this._then);

  final _TodoMetadataDto _self;
  final $Res Function(_TodoMetadataDto) _then;

/// Create a copy of TodoMetadataDto
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? priority = null,Object? tags = null,}) {
  return _then(_TodoMetadataDto(
priority: null == priority ? _self.priority : priority // ignore: cast_nullable_to_non_nullable
as String,tags: null == tags ? _self._tags : tags // ignore: cast_nullable_to_non_nullable
as List<String>,
  ));
}


}


/// @nodoc
mixin _$TodoResponseDto {

 int get id;@HasMin(1) String get title; bool get completed; DateTime get createdAt; TodoMetadataDto? get metadata;
/// Create a copy of TodoResponseDto
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TodoResponseDtoCopyWith<TodoResponseDto> get copyWith => _$TodoResponseDtoCopyWithImpl<TodoResponseDto>(this as TodoResponseDto, _$identity);

  /// Serializes this TodoResponseDto to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as TodoResponseDto;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TodoResponseDto&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.title, _this.title) || other.title == _this.title)&&(identical(other.completed, _this.completed) || other.completed == _this.completed)&&(identical(other.createdAt, _this.createdAt) || other.createdAt == _this.createdAt)&&(identical(other.metadata, _this.metadata) || other.metadata == _this.metadata));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as TodoResponseDto;
  return Object.hash(runtimeType,_this.id,_this.title,_this.completed,_this.createdAt,_this.metadata);
}

@override
String toString() {
  final _this = this as TodoResponseDto;
  return 'TodoResponseDto(id: ${_this.id}, title: ${_this.title}, completed: ${_this.completed}, createdAt: ${_this.createdAt}, metadata: ${_this.metadata})';
}


}

/// @nodoc
abstract mixin class $TodoResponseDtoCopyWith<$Res>  {
  factory $TodoResponseDtoCopyWith(TodoResponseDto value, $Res Function(TodoResponseDto) _then) = _$TodoResponseDtoCopyWithImpl;
@useResult
$Res call({
 int id,@HasMin(1) String title, bool completed, DateTime createdAt, TodoMetadataDto? metadata
});


$TodoMetadataDtoCopyWith<$Res>? get metadata;

}
/// @nodoc
class _$TodoResponseDtoCopyWithImpl<$Res>
    implements $TodoResponseDtoCopyWith<$Res> {
  _$TodoResponseDtoCopyWithImpl(this._self, this._then);

  final TodoResponseDto _self;
  final $Res Function(TodoResponseDto) _then;

/// Create a copy of TodoResponseDto
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? title = null,Object? completed = null,Object? createdAt = null,Object? metadata = freezed,}) {
  return _then(TodoResponseDto(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as int,title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,completed: null == completed ? _self.completed : completed // ignore: cast_nullable_to_non_nullable
as bool,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,metadata: freezed == metadata ? _self.metadata : metadata // ignore: cast_nullable_to_non_nullable
as TodoMetadataDto?,
  ));
}
/// Create a copy of TodoResponseDto
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$TodoMetadataDtoCopyWith<$Res>? get metadata {
    if (_self.metadata == null) {
    return null;
  }

  return $TodoMetadataDtoCopyWith<$Res>(_self.metadata!, (value) {
    return _then(_self.copyWith(metadata: value));
  });
}
}


/// Adds pattern-matching-related methods to [TodoResponseDto].
extension TodoResponseDtoPatterns on TodoResponseDto {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _TodoResponseDto value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _TodoResponseDto() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _TodoResponseDto value)  $default,){
final _that = this;
switch (_that) {
case _TodoResponseDto():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _TodoResponseDto value)?  $default,){
final _that = this;
switch (_that) {
case _TodoResponseDto() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int id, @HasMin(1)  String title,  bool completed,  DateTime createdAt,  TodoMetadataDto? metadata)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _TodoResponseDto() when $default != null:
return $default(_that.id,_that.title,_that.completed,_that.createdAt,_that.metadata);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int id, @HasMin(1)  String title,  bool completed,  DateTime createdAt,  TodoMetadataDto? metadata)  $default,) {final _that = this;
switch (_that) {
case _TodoResponseDto():
return $default(_that.id,_that.title,_that.completed,_that.createdAt,_that.metadata);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int id, @HasMin(1)  String title,  bool completed,  DateTime createdAt,  TodoMetadataDto? metadata)?  $default,) {final _that = this;
switch (_that) {
case _TodoResponseDto() when $default != null:
return $default(_that.id,_that.title,_that.completed,_that.createdAt,_that.metadata);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _TodoResponseDto implements TodoResponseDto {
  const _TodoResponseDto({required this.id, @HasMin(1) required this.title, required this.completed, required this.createdAt, this.metadata});
  factory _TodoResponseDto.fromJson(Map<String, dynamic> json) => _$TodoResponseDtoFromJson(json);

@override final  int id;
@override@HasMin(1) final  String title;
@override final  bool completed;
@override final  DateTime createdAt;
@override final  TodoMetadataDto? metadata;

/// Create a copy of TodoResponseDto
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$TodoResponseDtoCopyWith<_TodoResponseDto> get copyWith => __$TodoResponseDtoCopyWithImpl<_TodoResponseDto>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$TodoResponseDtoToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _TodoResponseDto&&(identical(other.id, id) || other.id == id)&&(identical(other.title, title) || other.title == title)&&(identical(other.completed, completed) || other.completed == completed)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt)&&(identical(other.metadata, metadata) || other.metadata == metadata));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,title,completed,createdAt,metadata);
}

@override
String toString() {
    return 'TodoResponseDto(id: $id, title: $title, completed: $completed, createdAt: $createdAt, metadata: $metadata)';
}


}

/// @nodoc
abstract mixin class _$TodoResponseDtoCopyWith<$Res> implements $TodoResponseDtoCopyWith<$Res> {
  factory _$TodoResponseDtoCopyWith(_TodoResponseDto value, $Res Function(_TodoResponseDto) _then) = __$TodoResponseDtoCopyWithImpl;
@override @useResult
$Res call({
 int id,@HasMin(1) String title, bool completed, DateTime createdAt, TodoMetadataDto? metadata
});


@override $TodoMetadataDtoCopyWith<$Res>? get metadata;

}
/// @nodoc
class __$TodoResponseDtoCopyWithImpl<$Res>
    implements _$TodoResponseDtoCopyWith<$Res> {
  __$TodoResponseDtoCopyWithImpl(this._self, this._then);

  final _TodoResponseDto _self;
  final $Res Function(_TodoResponseDto) _then;

/// Create a copy of TodoResponseDto
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? title = null,Object? completed = null,Object? createdAt = null,Object? metadata = freezed,}) {
  return _then(_TodoResponseDto(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as int,title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,completed: null == completed ? _self.completed : completed // ignore: cast_nullable_to_non_nullable
as bool,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,metadata: freezed == metadata ? _self.metadata : metadata // ignore: cast_nullable_to_non_nullable
as TodoMetadataDto?,
  ));
}

/// Create a copy of TodoResponseDto
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$TodoMetadataDtoCopyWith<$Res>? get metadata {
    if (_self.metadata == null) {
    return null;
  }

  return $TodoMetadataDtoCopyWith<$Res>(_self.metadata!, (value) {
    return _then(_self.copyWith(metadata: value));
  });
}
}


/// @nodoc
mixin _$TodoChangeResponseDto {

 int get sequence; TodoChangeType get type; TodoResponseDto get todo;
/// Create a copy of TodoChangeResponseDto
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TodoChangeResponseDtoCopyWith<TodoChangeResponseDto> get copyWith => _$TodoChangeResponseDtoCopyWithImpl<TodoChangeResponseDto>(this as TodoChangeResponseDto, _$identity);

  /// Serializes this TodoChangeResponseDto to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as TodoChangeResponseDto;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TodoChangeResponseDto&&(identical(other.sequence, _this.sequence) || other.sequence == _this.sequence)&&(identical(other.type, _this.type) || other.type == _this.type)&&(identical(other.todo, _this.todo) || other.todo == _this.todo));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as TodoChangeResponseDto;
  return Object.hash(runtimeType,_this.sequence,_this.type,_this.todo);
}

@override
String toString() {
  final _this = this as TodoChangeResponseDto;
  return 'TodoChangeResponseDto(sequence: ${_this.sequence}, type: ${_this.type}, todo: ${_this.todo})';
}


}

/// @nodoc
abstract mixin class $TodoChangeResponseDtoCopyWith<$Res>  {
  factory $TodoChangeResponseDtoCopyWith(TodoChangeResponseDto value, $Res Function(TodoChangeResponseDto) _then) = _$TodoChangeResponseDtoCopyWithImpl;
@useResult
$Res call({
 int sequence, TodoChangeType type, TodoResponseDto todo
});


$TodoResponseDtoCopyWith<$Res> get todo;

}
/// @nodoc
class _$TodoChangeResponseDtoCopyWithImpl<$Res>
    implements $TodoChangeResponseDtoCopyWith<$Res> {
  _$TodoChangeResponseDtoCopyWithImpl(this._self, this._then);

  final TodoChangeResponseDto _self;
  final $Res Function(TodoChangeResponseDto) _then;

/// Create a copy of TodoChangeResponseDto
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? sequence = null,Object? type = null,Object? todo = null,}) {
  return _then(TodoChangeResponseDto(
sequence: null == sequence ? _self.sequence : sequence // ignore: cast_nullable_to_non_nullable
as int,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as TodoChangeType,todo: null == todo ? _self.todo : todo // ignore: cast_nullable_to_non_nullable
as TodoResponseDto,
  ));
}
/// Create a copy of TodoChangeResponseDto
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$TodoResponseDtoCopyWith<$Res> get todo {
  
  return $TodoResponseDtoCopyWith<$Res>(_self.todo, (value) {
    return _then(_self.copyWith(todo: value));
  });
}
}


/// Adds pattern-matching-related methods to [TodoChangeResponseDto].
extension TodoChangeResponseDtoPatterns on TodoChangeResponseDto {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _TodoChangeResponseDto value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _TodoChangeResponseDto() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _TodoChangeResponseDto value)  $default,){
final _that = this;
switch (_that) {
case _TodoChangeResponseDto():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _TodoChangeResponseDto value)?  $default,){
final _that = this;
switch (_that) {
case _TodoChangeResponseDto() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int sequence,  TodoChangeType type,  TodoResponseDto todo)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _TodoChangeResponseDto() when $default != null:
return $default(_that.sequence,_that.type,_that.todo);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int sequence,  TodoChangeType type,  TodoResponseDto todo)  $default,) {final _that = this;
switch (_that) {
case _TodoChangeResponseDto():
return $default(_that.sequence,_that.type,_that.todo);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int sequence,  TodoChangeType type,  TodoResponseDto todo)?  $default,) {final _that = this;
switch (_that) {
case _TodoChangeResponseDto() when $default != null:
return $default(_that.sequence,_that.type,_that.todo);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _TodoChangeResponseDto implements TodoChangeResponseDto {
  const _TodoChangeResponseDto({required this.sequence, required this.type, required this.todo});
  factory _TodoChangeResponseDto.fromJson(Map<String, dynamic> json) => _$TodoChangeResponseDtoFromJson(json);

@override final  int sequence;
@override final  TodoChangeType type;
@override final  TodoResponseDto todo;

/// Create a copy of TodoChangeResponseDto
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$TodoChangeResponseDtoCopyWith<_TodoChangeResponseDto> get copyWith => __$TodoChangeResponseDtoCopyWithImpl<_TodoChangeResponseDto>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$TodoChangeResponseDtoToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _TodoChangeResponseDto&&(identical(other.sequence, sequence) || other.sequence == sequence)&&(identical(other.type, type) || other.type == type)&&(identical(other.todo, todo) || other.todo == todo));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,sequence,type,todo);
}

@override
String toString() {
    return 'TodoChangeResponseDto(sequence: $sequence, type: $type, todo: $todo)';
}


}

/// @nodoc
abstract mixin class _$TodoChangeResponseDtoCopyWith<$Res> implements $TodoChangeResponseDtoCopyWith<$Res> {
  factory _$TodoChangeResponseDtoCopyWith(_TodoChangeResponseDto value, $Res Function(_TodoChangeResponseDto) _then) = __$TodoChangeResponseDtoCopyWithImpl;
@override @useResult
$Res call({
 int sequence, TodoChangeType type, TodoResponseDto todo
});


@override $TodoResponseDtoCopyWith<$Res> get todo;

}
/// @nodoc
class __$TodoChangeResponseDtoCopyWithImpl<$Res>
    implements _$TodoChangeResponseDtoCopyWith<$Res> {
  __$TodoChangeResponseDtoCopyWithImpl(this._self, this._then);

  final _TodoChangeResponseDto _self;
  final $Res Function(_TodoChangeResponseDto) _then;

/// Create a copy of TodoChangeResponseDto
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? sequence = null,Object? type = null,Object? todo = null,}) {
  return _then(_TodoChangeResponseDto(
sequence: null == sequence ? _self.sequence : sequence // ignore: cast_nullable_to_non_nullable
as int,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as TodoChangeType,todo: null == todo ? _self.todo : todo // ignore: cast_nullable_to_non_nullable
as TodoResponseDto,
  ));
}

/// Create a copy of TodoChangeResponseDto
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$TodoResponseDtoCopyWith<$Res> get todo {
  
  return $TodoResponseDtoCopyWith<$Res>(_self.todo, (value) {
    return _then(_self.copyWith(todo: value));
  });
}
}


/// @nodoc
mixin _$TodoListResponseDto {

 List<TodoResponseDto> get items;
/// Create a copy of TodoListResponseDto
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TodoListResponseDtoCopyWith<TodoListResponseDto> get copyWith => _$TodoListResponseDtoCopyWithImpl<TodoListResponseDto>(this as TodoListResponseDto, _$identity);

  /// Serializes this TodoListResponseDto to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as TodoListResponseDto;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TodoListResponseDto&&const DeepCollectionEquality().equals(other.items, _this.items));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as TodoListResponseDto;
  return Object.hash(runtimeType,const DeepCollectionEquality().hash(_this.items));
}

@override
String toString() {
  final _this = this as TodoListResponseDto;
  return 'TodoListResponseDto(items: ${_this.items})';
}


}

/// @nodoc
abstract mixin class $TodoListResponseDtoCopyWith<$Res>  {
  factory $TodoListResponseDtoCopyWith(TodoListResponseDto value, $Res Function(TodoListResponseDto) _then) = _$TodoListResponseDtoCopyWithImpl;
@useResult
$Res call({
 List<TodoResponseDto> items
});




}
/// @nodoc
class _$TodoListResponseDtoCopyWithImpl<$Res>
    implements $TodoListResponseDtoCopyWith<$Res> {
  _$TodoListResponseDtoCopyWithImpl(this._self, this._then);

  final TodoListResponseDto _self;
  final $Res Function(TodoListResponseDto) _then;

/// Create a copy of TodoListResponseDto
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? items = null,}) {
  return _then(TodoListResponseDto(
items: null == items ? _self.items : items // ignore: cast_nullable_to_non_nullable
as List<TodoResponseDto>,
  ));
}

}


/// Adds pattern-matching-related methods to [TodoListResponseDto].
extension TodoListResponseDtoPatterns on TodoListResponseDto {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _TodoListResponseDto value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _TodoListResponseDto() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _TodoListResponseDto value)  $default,){
final _that = this;
switch (_that) {
case _TodoListResponseDto():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _TodoListResponseDto value)?  $default,){
final _that = this;
switch (_that) {
case _TodoListResponseDto() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( List<TodoResponseDto> items)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _TodoListResponseDto() when $default != null:
return $default(_that.items);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( List<TodoResponseDto> items)  $default,) {final _that = this;
switch (_that) {
case _TodoListResponseDto():
return $default(_that.items);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( List<TodoResponseDto> items)?  $default,) {final _that = this;
switch (_that) {
case _TodoListResponseDto() when $default != null:
return $default(_that.items);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _TodoListResponseDto implements TodoListResponseDto {
  const _TodoListResponseDto({required  List<TodoResponseDto> items}): _items = items;
  factory _TodoListResponseDto.fromJson(Map<String, dynamic> json) => _$TodoListResponseDtoFromJson(json);

 final  List<TodoResponseDto> _items;
@override List<TodoResponseDto> get items {
  if (_items is EqualUnmodifiableListView) return _items;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_items);
}


/// Create a copy of TodoListResponseDto
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$TodoListResponseDtoCopyWith<_TodoListResponseDto> get copyWith => __$TodoListResponseDtoCopyWithImpl<_TodoListResponseDto>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$TodoListResponseDtoToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _TodoListResponseDto&&const DeepCollectionEquality().equals(other.items, _items));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(_items));
}

@override
String toString() {
    return 'TodoListResponseDto(items: $items)';
}


}

/// @nodoc
abstract mixin class _$TodoListResponseDtoCopyWith<$Res> implements $TodoListResponseDtoCopyWith<$Res> {
  factory _$TodoListResponseDtoCopyWith(_TodoListResponseDto value, $Res Function(_TodoListResponseDto) _then) = __$TodoListResponseDtoCopyWithImpl;
@override @useResult
$Res call({
 List<TodoResponseDto> items
});




}
/// @nodoc
class __$TodoListResponseDtoCopyWithImpl<$Res>
    implements _$TodoListResponseDtoCopyWith<$Res> {
  __$TodoListResponseDtoCopyWithImpl(this._self, this._then);

  final _TodoListResponseDto _self;
  final $Res Function(_TodoListResponseDto) _then;

/// Create a copy of TodoListResponseDto
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? items = null,}) {
  return _then(_TodoListResponseDto(
items: null == items ? _self._items : items // ignore: cast_nullable_to_non_nullable
as List<TodoResponseDto>,
  ));
}


}


/// @nodoc
mixin _$DeleteTodoResponseDto {

 bool get deleted;
/// Create a copy of DeleteTodoResponseDto
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$DeleteTodoResponseDtoCopyWith<DeleteTodoResponseDto> get copyWith => _$DeleteTodoResponseDtoCopyWithImpl<DeleteTodoResponseDto>(this as DeleteTodoResponseDto, _$identity);

  /// Serializes this DeleteTodoResponseDto to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as DeleteTodoResponseDto;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is DeleteTodoResponseDto&&(identical(other.deleted, _this.deleted) || other.deleted == _this.deleted));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as DeleteTodoResponseDto;
  return Object.hash(runtimeType,_this.deleted);
}

@override
String toString() {
  final _this = this as DeleteTodoResponseDto;
  return 'DeleteTodoResponseDto(deleted: ${_this.deleted})';
}


}

/// @nodoc
abstract mixin class $DeleteTodoResponseDtoCopyWith<$Res>  {
  factory $DeleteTodoResponseDtoCopyWith(DeleteTodoResponseDto value, $Res Function(DeleteTodoResponseDto) _then) = _$DeleteTodoResponseDtoCopyWithImpl;
@useResult
$Res call({
 bool deleted
});




}
/// @nodoc
class _$DeleteTodoResponseDtoCopyWithImpl<$Res>
    implements $DeleteTodoResponseDtoCopyWith<$Res> {
  _$DeleteTodoResponseDtoCopyWithImpl(this._self, this._then);

  final DeleteTodoResponseDto _self;
  final $Res Function(DeleteTodoResponseDto) _then;

/// Create a copy of DeleteTodoResponseDto
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? deleted = null,}) {
  return _then(DeleteTodoResponseDto(
deleted: null == deleted ? _self.deleted : deleted // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [DeleteTodoResponseDto].
extension DeleteTodoResponseDtoPatterns on DeleteTodoResponseDto {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _DeleteTodoResponseDto value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _DeleteTodoResponseDto() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _DeleteTodoResponseDto value)  $default,){
final _that = this;
switch (_that) {
case _DeleteTodoResponseDto():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _DeleteTodoResponseDto value)?  $default,){
final _that = this;
switch (_that) {
case _DeleteTodoResponseDto() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( bool deleted)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _DeleteTodoResponseDto() when $default != null:
return $default(_that.deleted);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( bool deleted)  $default,) {final _that = this;
switch (_that) {
case _DeleteTodoResponseDto():
return $default(_that.deleted);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( bool deleted)?  $default,) {final _that = this;
switch (_that) {
case _DeleteTodoResponseDto() when $default != null:
return $default(_that.deleted);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _DeleteTodoResponseDto implements DeleteTodoResponseDto {
  const _DeleteTodoResponseDto({this.deleted = true});
  factory _DeleteTodoResponseDto.fromJson(Map<String, dynamic> json) => _$DeleteTodoResponseDtoFromJson(json);

@override@JsonKey() final  bool deleted;

/// Create a copy of DeleteTodoResponseDto
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$DeleteTodoResponseDtoCopyWith<_DeleteTodoResponseDto> get copyWith => __$DeleteTodoResponseDtoCopyWithImpl<_DeleteTodoResponseDto>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$DeleteTodoResponseDtoToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _DeleteTodoResponseDto&&(identical(other.deleted, deleted) || other.deleted == deleted));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,deleted);
}

@override
String toString() {
    return 'DeleteTodoResponseDto(deleted: $deleted)';
}


}

/// @nodoc
abstract mixin class _$DeleteTodoResponseDtoCopyWith<$Res> implements $DeleteTodoResponseDtoCopyWith<$Res> {
  factory _$DeleteTodoResponseDtoCopyWith(_DeleteTodoResponseDto value, $Res Function(_DeleteTodoResponseDto) _then) = __$DeleteTodoResponseDtoCopyWithImpl;
@override @useResult
$Res call({
 bool deleted
});




}
/// @nodoc
class __$DeleteTodoResponseDtoCopyWithImpl<$Res>
    implements _$DeleteTodoResponseDtoCopyWith<$Res> {
  __$DeleteTodoResponseDtoCopyWithImpl(this._self, this._then);

  final _DeleteTodoResponseDto _self;
  final $Res Function(_DeleteTodoResponseDto) _then;

/// Create a copy of DeleteTodoResponseDto
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? deleted = null,}) {
  return _then(_DeleteTodoResponseDto(
deleted: null == deleted ? _self.deleted : deleted // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

// dart format on
