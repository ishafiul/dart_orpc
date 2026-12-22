import 'dart:io';
import 'dart:isolate';

import 'package:build/build.dart';
import 'package:build_test/build_test.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_generator/dart_orpc_generator.dart';
import 'package:dart_orpc_generator/src/typescript/typescript_types.dart';
import 'package:test/test.dart';

void main() {
  group('Given a server package with the TypeScript builder on', () {
    test('When it builds Then the client matches the golden', () async {
      final run = await _build(_sources);

      expect(run.result.errors, isEmpty);
      final output = run.read('typescript/client.ts');
      await _expectGolden(
        output.substring(0, output.indexOf('/** An error the server answered')),
      );
    });

    test('When it builds twice Then the output is the same', () async {
      final [first, second] = [
        (await _build(_sources)).read('typescript/client.ts'),
        (await _build(_sources)).read('typescript/client.ts'),
      ];
      expect(first, second);
    });

    test(
      'When a method has a summary and is deprecated Then its doc says so',
      () async {
        final run = await _build({
          ..._sources,
          'lib/app.dart': _app.replaceFirst(
            '@RpcMethod()\n  String ping()',
            "@Deprecated('Use ready.')\n"
                "  @RpcMethod(summary: 'Say hello')\n  String ping()",
          ),
        });

        expect(run.result.errors, isEmpty);
        expect(
          run.read('typescript/client.ts'),
          contains(
            '   * Say hello\n   * @deprecated Use ready.\n   */\n  ping(',
          ),
        );
      },
    );

    test('When output is set Then the file is written there', () async {
      final run = await _build(
        _sources,
        options: {..._options, 'output': 'web/src/api.ts'},
      );

      expect(run.outputs, ['web/src/api.ts']);
    });
  });

  group('Given the TypeScript builder options', () {
    test('When root_module is not set Then nothing is written', () async {
      final run = await _build(_sources, options: const {});

      expect(run.result.succeeded, isTrue);
      expect(run.outputs, isEmpty);
    });

    for (final (name, options) in [
      ('a root module outside lib', {'root_module': 'bin/app.dart'}),
      ('a root module that is not text', {'root_module': 1}),
      for (final output in ['client.js', '/client.ts', '../client.ts', 1])
        ('the output $output', {..._options, 'output': output}),
    ]) {
      test('When they have $name Then the builder refuses them', () {
        expect(
          () => dartOrpcTypeScriptBuilder(BuilderOptions(options)),
          throwsArgumentError,
        );
      });
    }

    test('When the root library is missing Then the build fails', () async {
      final run = await _build(
        _sources,
        options: {'root_module': 'lib/nope.dart'},
      );

      expect(run.result.errors.join(), contains('is not a Dart library'));
    });

    test('When the root library has no module Then the build fails', () async {
      final run = await _build(
        _sources,
        options: {'root_module': 'lib/dtos.dart'},
      );

      expect(run.result.errors.join(), contains('but declares 0'));
    });
  });

  group('Given DTO schemas', () {
    String emit(DtoSchemaMetadata schema) {
      final types = TypeScriptTypes([schema], reservedNames: {'RpcError'})
        ..reference(schema.name);
      return types.declarations.join('\n');
    }

    test('When a name is taken Then the type gets an underscore', () {
      for (final name in ['Response', 'RpcError']) {
        final types = TypeScriptTypes(
          [
            DtoSchemaMetadata(name: name, fields: const []),
            DtoSchemaMetadata(name: '${name}_', fields: const []),
          ],
          reservedNames: {'RpcError'},
        );

        expect(types.reference(name), '${name}__');
        expect(types.reference('${name}_'), '${name}_');
      }
    });

    test('When a DTO holds itself Then it is declared once', () {
      expect(
        emit(
          const DtoSchemaMetadata(
            name: 'Node',
            fields: [
              DtoFieldMetadata(
                wireName: 'children',
                type: DtoListType(DtoObjectType('Node'), elementNullable: true),
              ),
              DtoFieldMetadata(
                wireName: 'by-name',
                type: DtoMapType(DtoObjectType('Node'), valueNullable: true),
              ),
            ],
          ),
        ),
        'export interface Node {\n'
        '  children: Array<Node | null>;\n'
        '  "by-name": Record<string, Node | null>;\n'
        '}\n',
      );
    });

    test('When fields have constraints Then they are JSDoc tags', () {
      final output = emit(
        const DtoSchemaMetadata(
          name: 'Input',
          fields: [
            DtoFieldMetadata(
              wireName: 'code',
              type: DtoStringType(),
              constraints: DtoFieldConstraints(length: 4, pattern: '^a*/b'),
            ),
            DtoFieldMetadata(
              wireName: 'tags',
              type: DtoListType(DtoStringType()),
              constraints: DtoFieldConstraints(max: 3),
            ),
            DtoFieldMetadata(
              wireName: 'level',
              type: DtoEnumType([1, 'two']),
              required: false,
              defaultValue: 1,
            ),
            DtoFieldMetadata(wireName: 'any', type: DtoAnyType()),
            DtoFieldMetadata(
              wireName: 'link',
              type: DtoStringType(),
              constraints: DtoFieldConstraints(
                format: DtoStringFormat.url,
                startsWith: 'https://',
                endsWith: '.html',
                contains: 'docs',
                allowedSchemes: ['https', 'http'],
              ),
            ),
          ],
        ),
      );

      expect(
        output,
        contains(
          '@format url\n   * @startsWith https://\n   * @endsWith .html\n'
          '   * @contains docs\n   * @allowedSchemes https, http\n',
        ),
      );
      expect(output, contains('@minLength 4\n   * @maxLength 4'));
      expect(output, contains(r'@pattern ^a*\/b'));
      expect(output, contains('/** @maxItems 3 */'));
      expect(output, contains('/** @default 1 */\n  level?: 1 | "two";'));
      expect(output, contains('any: unknown;'));
    });
  });
}

const _options = <String, Object?>{'root_module': 'lib/app.dart'};

typedef _Run = ({
  TestBuilderResult result,
  List<String> outputs,
  String Function(String path) read,
});

Future<_Run> _build(
  Map<String, String> sources, {
  Map<String, Object?> options = _options,
}) async {
  final readerWriter = TestReaderWriter(rootPackage: 'a');
  await readerWriter.testing.loadIsolateSources();
  final result = await testBuilder(
    dartOrpcTypeScriptBuilder(BuilderOptions(options)),
    {for (final MapEntry(:key, :value) in sources.entries) 'a|$key': value},
    rootPackage: 'a',
    readerWriter: readerWriter,
  );
  return (
    result: result,
    outputs: [for (final asset in result.outputs) asset.path],
    read: (path) => readerWriter.testing.readString(
      AssetId('a', '.dart_tool/build/generated/a/$path'),
    ),
  );
}

/// Compares [actual] with the golden. Set `UPDATE_GOLDENS=1` to rewrite it.
Future<void> _expectGolden(String actual) async {
  final library = await Isolate.resolvePackageUri(
    Uri.parse('package:dart_orpc_generator/'),
  );
  final file = File.fromUri(
    library!.resolve('../test/goldens/typescript/client.ts.golden'),
  );
  if (Platform.environment['UPDATE_GOLDENS'] == '1') {
    file
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(actual);
    return;
  }
  expect(actual, file.readAsStringSync());
}

const _sources = {
  'lib/app.dart': _app,
  'lib/dtos.dart': _dtos,
  'lib/shop.dart': _shop,
};

const _app = '''
import 'package:dart_orpc/dart_orpc.dart';

import 'dtos.dart';
import 'shop.dart';

@Module(imports: [ShopModule], controllers: [StatusController])
final class AppModule {
  const AppModule();
}

@Controller('status')
final class StatusController {
  @RpcMethod()
  String ping() => 'pong';

  @RpcMethod()
  num? load() => null;

  @RpcMethod()
  bool ready() => true;

  @RpcMethod()
  Future<void> reset() async {}

  @RpcMethod()
  Future<PlainDto> plain(@RpcInput() PlainDto input) async => input;
}
''';

const _shop = '''
import 'package:dart_orpc/dart_orpc.dart';

import 'dtos.dart';

@Module(controllers: [ShopController])
final class ShopModule {
  const ShopModule();
}

@Controller('shop')
final class ShopController {
  /// Takes and returns a union.
  @RpcMethod(name: 'measure', description: 'Measures a shape. */ Not code.')
  Shape measure(@RpcInput() Shape shape) => shape;

  @RpcMethod(errors: [RpcErrorCode.notFound, OutOfStock])
  CursorPage<TagDto> page(@RpcInput() UploadDto input) =>
      const CursorPage(items: []);

  @RpcMethod()
  Stream<TagDto> watch() => const Stream.empty();

  @RpcMethod()
  Future<int> import(@RpcInput() Stream<TagDto> tags) => tags.length;
}
''';

const _dtos = r'''
import 'package:dart_orpc/dart_orpc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:luthor/luthor.dart';

final class PlainDto {
  const PlainDto({required this.name});

  factory PlainDto.fromJson(Map<String, Object?> json) =>
      PlainDto(name: json['name']! as String);

  final String name;

  Map<String, Object?> toJson() => {'name': name};
}

@luthor
class TagDto {
  const TagDto({required this.label, this.weight});

  factory TagDto.fromJson(Map<String, dynamic> json) =>
      throw UnimplementedError();

  final String label;
  final int? weight;

  Map<String, dynamic> toJson() => {'label': label};
}

@luthor
class UploadDto {
  const UploadDto({required this.tags, required this.image});

  factory UploadDto.fromJson(Map<String, dynamic> json) =>
      throw UnimplementedError();

  final Map<String, TagDto> tags;
  final RpcFile image;

  Map<String, dynamic> toJson() => throw UnimplementedError();
}

// The dart_orpc builder writes this mixin in a real build.
mixin _$OutOfStockRpcError implements RpcErrorDetails {
  @override
  RpcErrorCode get code => throw UnimplementedError();

  @override
  String get defaultMessage => throw UnimplementedError();
}

@RpcError('OUT_OF_STOCK', status: 409, message: 'Out of stock.')
final class OutOfStock with _$OutOfStockRpcError {
  const OutOfStock({required this.sku});

  factory OutOfStock.fromJson(Map<String, Object?> json) =>
      OutOfStock(sku: json['sku']! as String);

  final String sku;

  Map<String, Object?> toJson() => {'sku': sku};
}

@Freezed(unionKey: 'kind')
sealed class Shape {
  const Shape();

  const factory Shape.circle({@HasMin(0) required double radius}) = Circle;

  const factory Shape.square({required int side, TagDto? tag}) = Square;

  factory Shape.fromJson(Map<String, dynamic> json) =>
      throw UnimplementedError();

  Map<String, dynamic> toJson();
}

final class Circle extends Shape {
  const Circle({required this.radius});

  final double radius;

  @override
  Map<String, dynamic> toJson() => {'kind': 'circle', 'radius': radius};
}

final class Square extends Shape {
  const Square({required this.side, this.tag});

  final int side;
  final TagDto? tag;

  @override
  Map<String, dynamic> toJson() => {'kind': 'square', 'side': side};
}
''';
