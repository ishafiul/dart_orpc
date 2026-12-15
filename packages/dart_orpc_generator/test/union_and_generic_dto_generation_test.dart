import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:test/test.dart';

import 'support/generator_test_harness.dart';

void main() {
  group('Given procedures that use a union and generic DTO instances', () {
    late GeneratorBuilderRun run;

    setUpAll(() async {
      run = await runModuleBuilder(_source());
    });

    test('When the builder runs Then the output is valid Dart', () {
      expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
      expect(parseString(content: run.generatedOutput).errors, isEmpty);
    });

    test('When the builder runs Then the union schema lists variants', () {
      expect(
        run.compactOutput,
        contains(
          "DtoSchemaMetadata.union(name: 'Shape', union: DtoUnionMetadata("
          "discriminator: 'kind', variants: [DtoUnionVariant(value: 'circle', "
          "component: 'Circle'), DtoUnionVariant(value: 'sq', component: "
          "'ShapeBigSquare')]))",
        ),
      );
    });

    test('When the builder runs Then each variant has its discriminator', () {
      expect(
        run.compactOutput,
        contains(
          "DtoSchemaMetadata(name: 'Circle', fields: [DtoFieldMetadata("
          "wireName: 'kind', type: DtoEnumType(['circle'])), "
          "DtoFieldMetadata(wireName: 'radius', type: DtoNumberType(), "
          'constraints: DtoFieldConstraints(min: 0))])',
        ),
      );
      expect(
        run.compactOutput,
        contains(
          "DtoSchemaMetadata(name: 'ShapeBigSquare', fields: ["
          "DtoFieldMetadata(wireName: 'kind', type: DtoEnumType(['sq'])), "
          "DtoFieldMetadata(wireName: 'side', type: DtoIntegerType()), "
          "DtoFieldMetadata(wireName: 'tag', type: DtoObjectType('TagDto'), "
          'nullable: true, required: false)])',
        ),
      );
    });

    test('When the builder runs Then generic instances have type codes', () {
      expect(
        run.compactOutput,
        contains(
          "DtoSchemaMetadata(name: 'CursorPageShape', typeCode: "
          "'CursorPage<Shape>', fields: [DtoFieldMetadata(wireName: 'items', "
          "type: DtoListType(DtoObjectType('Shape'))), DtoFieldMetadata("
          "wireName: 'nextCursor', type: DtoStringType(), nullable: true, "
          'required: false)])',
        ),
      );
      expect(
        run.compactOutput,
        contains("name: 'CursorPageTagDto', typeCode: 'CursorPage<TagDto>'"),
      );
    });

    test('When the builder runs Then validators reuse luthor schemas', () {
      expect(
        run.compactOutput,
        contains(
          r'final LuthorDtoValidators _$appModuleDtoValidators = '
          r'LuthorDtoValidators(_$createAppModuleDtoSchemaRegistry(), '
          r"schemas: {'TagDto': $TagDtoSchema});",
        ),
      );
    });

    test('When the builder runs Then union input is validated by them', () {
      expect(
        run.compactOutput,
        contains(
          'decodeInput: (rawInput) => decodeRpcInputWithLuthor<Shape>('
          "rawInput: rawInput, method: 'shape.area', validate: (json) => "
          r"_$appModuleDtoValidators.validate('Shape', json, fromJson: "
          "(json) => Shape.fromJson(expectJsonObject(json, context: "
          "'shape.area')))),",
        ),
      );
    });

    test('When the builder runs Then the REST route reads the whole body', () {
      expect(
        run.compactOutput,
        contains(
          'final rawInput = decodeRestRpcInputBody(request, route: '
          "'POST /shapes/area', parameterName: 'shape');",
        ),
      );
    });

    test('When the builder runs Then generic output encodes its items', () {
      expect(
        run.compactOutput,
        contains(
          'encodeRpcOutputJsonWithLuthor<CursorPage<Shape>>(output: output, '
          "method: 'shape.list', toJson: (output) => output.toJson((item) => "
          'item.toJson()), validateJson: (json) => '
          r"_$appModuleDtoValidators.validateJson('CursorPageShape', json))",
        ),
      );
    });

    test('When the builder runs Then the client decodes generic output', () {
      expect(
        run.compactOutput,
        contains(
          'decode: (json) => CursorPage<Shape>.fromJson(expectJsonObject('
          "json, context: 'RPC response for \"shape.list\"'), (json) => "
          "Shape.fromJson(expectJsonObject(json, context: 'RPC response for "
          "\"shape.list\"'))));",
        ),
      );
    });

    test('When the builder runs Then the client sends the named input', () {
      expect(
        run.compactOutput,
        contains("method: 'shape.area', input: shape.toJson(),"),
      );
    });

    test('When the builder runs Then scalar type arguments are cast', () {
      expect(
        run.compactOutput,
        contains(
          'toJson: (output) => output.toJson((item) => item), '
          r'validateJson: (json) => _$appModuleDtoValidators.validateJson('
          "'CursorPageString', json))",
        ),
      );
      expect(
        run.compactOutput,
        contains(
          "'RPC response for \"shape.names\"'), (json) => json as String));",
        ),
      );
    });

    test('When the builder runs Then variants get no field refs', () {
      expect(
        run.generatedFieldRefs,
        contains('abstract final class TagDtoFields'),
      );
      expect(run.generatedFieldRefs, isNot(contains('CircleFields')));
      expect(run.generatedFieldRefs, isNot(contains('ShapeFields')));
    });

    test('When the builder runs Then core types are not imported', () {
      expect(run.generatedOutput, isNot(contains('dart_orpc_core/src')));
    });
  });

  group('Given unsupported union and generic declarations', () {
    for (final (name, source, message) in [
      (
        'a generic input',
        _source(
          extraMethod:
              '@RpcMethod() int count(@RpcInput() '
              'CursorPage<TagDto> page) => 0;',
        ),
        'takes the generic DTO "CursorPage<TagDto>" as input. Generic DTOs '
            'describe outputs only',
      ),
      (
        'a union input on a GET route',
        _source(
          extraMethod:
              "@RpcMethod(path: RestMapping.get('/shapes/x')) "
              'int count(@RpcInput() Shape shape) => 0;',
        ),
        'takes the union DTO "Shape" as input on a GET route, which has no '
            'request body',
      ),
      (
        'a union without @Freezed',
        _source(unionAnnotation: ''),
        'DTO "Shape" is a union of factory constructors without @Freezed',
      ),
      (
        'a union with a fallback',
        _source(unionAnnotation: "@Freezed(fallbackUnion: 'circle')"),
        'Union DTO "Shape" sets @Freezed(fallbackUnion:)',
      ),
      (
        'a variant field named like the discriminator',
        _source(unionAnnotation: "@Freezed(unionKey: 'side')"),
        'Union DTO "Shape" variant "sq" has a field serialized as "side", '
            'the discriminator key',
      ),
    ]) {
      test('When $name is built Then generation fails', () async {
        final run = await runModuleBuilder(source);

        expect(run.succeeded, isFalse);
        expect(run.errors.join('\n'), contains(message));
      });
    }
  });
}

String _source({
  String unionAnnotation =
      "@Freezed(unionKey: 'kind', unionValueCase: FreezedUnionCase.snake)",
  String extraMethod = '',
}) =>
    '''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:luthor/luthor.dart';

@luthor
class TagDto {
  const TagDto({required this.label});

  factory TagDto.fromJson(Map<String, dynamic> json) =>
      TagDto(label: json['label'] as String);

  final String label;

  Map<String, dynamic> toJson() => {'label': label};
}

$unionAnnotation
sealed class Shape {
  const Shape();

  const factory Shape.circle({@HasMin(0) required double radius}) = Circle;

  @FreezedUnionValue('sq')
  const factory Shape.bigSquare({required int side, TagDto? tag}) = _BigSquare;

  factory Shape.fromJson(Map<String, dynamic> json) =>
      throw UnimplementedError();

  Map<String, dynamic> toJson();
}

final class Circle extends Shape {
  const Circle({required this.radius});

  factory Circle.fromJson(Map<String, dynamic> json) =>
      Circle(radius: (json['radius'] as num).toDouble());

  final double radius;

  @override
  Map<String, dynamic> toJson() => {'kind': 'circle', 'radius': radius};
}

final class _BigSquare extends Shape {
  const _BigSquare({required this.side, this.tag});

  final int side;
  final TagDto? tag;

  @override
  Map<String, dynamic> toJson() => {'kind': 'sq', 'side': side};
}

@Module(controllers: [ShapeController])
final class AppModule {
  const AppModule();
}

@Controller('shape')
final class ShapeController {
  @RpcMethod(path: RestMapping.post('/shapes/area'))
  double area(@RpcInput() Shape shape) => 0;

  @RpcMethod()
  CursorPage<Shape> list() => const CursorPage(items: []);

  @RpcMethod()
  Future<CursorPage<String>> names() async => const CursorPage(items: []);

  @RpcMethod()
  Stream<CursorPage<TagDto>> watch() => const Stream.empty();

  $extraMethod
}
''';
