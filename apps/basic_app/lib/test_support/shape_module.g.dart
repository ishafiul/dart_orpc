// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'shape_module.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

Circle _$CircleFromJson(Map<String, dynamic> json) => Circle(
  radius: (json['radius'] as num).toDouble(),
  $type: json['kind'] as String?,
);

Map<String, dynamic> _$CircleToJson(Circle instance) => <String, dynamic>{
  'radius': instance.radius,
  'kind': instance.$type,
};

Rectangle _$RectangleFromJson(Map<String, dynamic> json) => Rectangle(
  width: (json['width'] as num).toDouble(),
  height: (json['height'] as num).toDouble(),
  $type: json['kind'] as String?,
);

Map<String, dynamic> _$RectangleToJson(Rectangle instance) => <String, dynamic>{
  'width': instance.width,
  'height': instance.height,
  'kind': instance.$type,
};
