import 'dart:math' as math;

import 'package:dart_orpc/dart_orpc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'shape_module.freezed.dart';
part 'shape_module.g.dart';

const _catalogPageSize = 2;

@Freezed(unionKey: 'kind')
sealed class Shape with _$Shape {
  const factory Shape.circle({@HasMin(0) required double radius}) = Circle;

  const factory Shape.rectangle({
    @HasMin(0) required double width,
    @HasMin(0) required double height,
  }) = Rectangle;

  factory Shape.fromJson(Map<String, dynamic> json) => _$ShapeFromJson(json);
}

final List<Shape> shapeCatalog = List.unmodifiable(const [
  Shape.circle(radius: 1),
  Shape.rectangle(width: 2, height: 3),
  Shape.circle(radius: 2),
]);

@Controller('shape')
final class ShapeController {
  @RpcMethod(
    name: 'area',
    path: RestMapping.post('/shapes/area'),
    description: 'The area of a shape.',
  )
  double area(@RpcInput() Shape shape) => switch (shape) {
    Circle(:final radius) => math.pi * radius * radius,
    Rectangle(:final width, :final height) => width * height,
  };

  @RpcMethod(
    name: 'scale',
    path: RestMapping.post('/shapes/scale'),
    description: 'The shape at twice its size.',
  )
  Shape scale(@RpcInput() Shape shape) => switch (shape) {
    Circle(:final radius) => Shape.circle(radius: radius * 2),
    Rectangle(:final width, :final height) => Shape.rectangle(
      width: width * 2,
      height: height * 2,
    ),
  };

  @RpcMethod(
    name: 'catalog',
    path: RestMapping.get('/shapes'),
    description: 'The first page of the shape catalog.',
  )
  CursorPage<Shape> catalog() => CursorPage.fromOverfetch(
    shapeCatalog,
    limit: _catalogPageSize,
    cursorOf: (shape) => '${shapeCatalog.indexOf(shape)}',
  );

  @RpcMethod(
    name: 'match',
    path: RestMapping.post('/shapes/match'),
    description: 'The same shape from the catalog, or null.',
  )
  Future<Shape?> match(@RpcInput() Shape shape) async =>
      shapeCatalog.where((candidate) => candidate == shape).firstOrNull;

  @RpcMethod(name: 'broken', description: 'A shape that breaks its schema.')
  Shape broken() => const Shape.circle(radius: -1);
}

@Module(controllers: [ShapeController])
final class ShapeModule {
  const ShapeModule();
}
