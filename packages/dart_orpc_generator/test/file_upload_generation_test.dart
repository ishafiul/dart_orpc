import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:test/test.dart';

import 'support/generator_test_harness.dart';

void main() {
  group('Given a procedure whose input DTO has file fields', () {
    late GeneratorBuilderRun run;

    setUpAll(() async {
      run = await runModuleBuilder(_source());
    });

    test('When the builder runs Then the output is valid Dart', () {
      expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
      expect(parseString(content: run.generatedOutput).errors, isEmpty);
    });

    test(
      'When the builder runs Then file fields are described with their limits',
      () {
        expect(
          run.compactOutput,
          contains(
            "DtoFieldMetadata(wireName: 'avatar', type: DtoFileType(maxBytes: "
            "1024, contentTypes: ['image/png', 'image/*']))",
          ),
        );
        expect(
          run.compactOutput,
          contains(
            "DtoFieldMetadata(wireName: 'attachments', type: DtoListType("
            'DtoFileType()), nullable: true, required: false)',
          ),
        );
      },
    );

    test('When the builder runs Then the input is validated from metadata', () {
      expect(
        run.compactOutput,
        contains(
          r"validate: (json) => _$appModuleDtoValidators.validate('UploadDto', "
          'json, fromJson: (json) => UploadDto.fromJson(expectJsonObject(json, '
          "context: 'files.upload')))),",
        ),
      );
    });

    test('When the builder runs Then the REST route reads the whole body', () {
      expect(
        run.compactOutput,
        contains(
          'final rawInput = decodeRestRpcInputBody(request, route: '
          "'POST /files', parameterName: 'input');",
        ),
      );
    });

    test(
      'When the builder runs Then the client sends the input with its files',
      () {
        expect(
          run.compactOutput,
          contains("method: 'files.upload', input: input.toJson(),"),
        );
      },
    );
  });

  test('Given a file DTO on a route with a path parameter When the builder runs Then the field comes from the path and files from the body', () async {
    final run = await runModuleBuilder(
      _source(path: "RestMapping.post('/files/:title')"),
    );

    expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
    expect(run.compactOutput, contains("pathParameters['title']"));
    expect(
      run.compactOutput,
      contains("decodeRestRpcInputBody(request, route: 'POST /files/:title'"),
    );
  });

  group('Given unsupported file declarations', () {
    for (final (name, source, message) in [
      (
        'a file output',
        _source(output: 'RpcFile'),
        'RPC method "upload" returns files',
      ),
      (
        'a file in a stream event',
        _source(output: 'Stream<UploadDto>'),
        'RPC method "upload" returns files',
      ),
      (
        'a file bound to a query parameter',
        _source(
          binding: "@RpcInput(binding: RpcInputBinding(query: [RpcInputField('avatar')]))",
        ),
        'binds file field "avatar" to query; files can only be in the body',
      ),
      (
        'a file input on GET',
        _source(path: "RestMapping.get('/files')"),
        'RPC method "upload" takes files, so its REST mapping needs a body',
      ),
      (
        'a non-positive size limit',
        _source(limits: '@FileLimits(maxBytes: 0)'),
        'has FileLimits maxBytes 0; it must be positive',
      ),
      (
        'an invalid media type',
        _source(limits: "@FileLimits(contentTypes: ['png'])"),
        'lists "png" in FileLimits',
      ),
    ]) {
      test('When it has $name Then the build fails', () async {
        final run = await runModuleBuilder(source);

        expect(run.succeeded, isFalse);
        expect(run.errors.join('\n'), contains(message));
      });
    }
  });
}

String _source({
  String output = 'int',
  String binding = '@RpcInput()',
  String path = "RestMapping.post('/files')",
  String limits =
      "@FileLimits(maxBytes: 1024, contentTypes: ['image/png', 'image/*'])",
}) =>
    '''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';

part 'example.g.dart';

@Module(controllers: [FilesController])
final class AppModule {
  const AppModule();
}

@Controller('files')
final class FilesController {
  @RpcMethod(path: $path)
  $output upload($binding UploadDto input) => throw UnimplementedError();
}

final class UploadDto {
  const UploadDto({
    required this.title,
    required this.avatar,
    this.attachments,
  });

  factory UploadDto.fromJson(Map<String, Object?> json) =>
      throw UnimplementedError();

  final String title;
  $limits
  final RpcFile avatar;
  final List<RpcFile>? attachments;

  Map<String, Object?> toJson() => {
    'title': title,
    'avatar': avatar,
    'attachments': attachments,
  };
}
''';
