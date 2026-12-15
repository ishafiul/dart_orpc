import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_luthor/dart_orpc_luthor.dart';
import 'package:test/test.dart';

const _upload = DtoSchemaMetadata(
  name: 'UploadDto',
  fields: [
    DtoFieldMetadata(
      wireName: 'avatar',
      type: DtoFileType(maxBytes: 3, contentTypes: ['image/*']),
    ),
    DtoFieldMetadata(
      wireName: 'attachments',
      type: DtoListType(DtoFileType()),
      required: false,
      nullable: true,
    ),
  ],
);

void main() {
  final validators = LuthorDtoValidators(DtoSchemaRegistry(const [_upload]));

  List<String> issuesOf(Map<String, Object?> json) => switch (validators
      .validateJson('UploadDto', json)) {
    ValidationFailure(:final issues) => [
      for (final issue in issues) '${issue.path.join('.')}: ${issue.message}',
    ],
    ValidationSuccess() => const [],
  };

  RpcFile image(int size, {String type = 'image/png'}) =>
      RpcFile(filename: 'a', bytes: List.filled(size, 0), contentType: type);

  group('Given a DTO with file fields', () {
    test('When the files fit their limits then the input is valid', () {
      final avatar = image(3);

      final result = validators.validateJson('UploadDto', {
        'avatar': avatar,
        'attachments': [image(10, type: 'text/plain')],
      });

      expect(result, isA<ValidationSuccess<Object?>>());
      expect(
        ((result as ValidationSuccess).data as Map<String, Object?>)['avatar'],
        same(avatar),
      );
    });

    test('When a file is too large then the issue names the limit', () {
      expect(issuesOf({'avatar': image(4)}), [
        'avatar: avatar must be at most 3 bytes',
      ]);
    });

    test('When a file has another media type then the issue lists the accepted ones', () {
      expect(issuesOf({'avatar': image(1, type: 'text/plain')}), [
        'avatar: avatar must be one of image/*',
      ]);
    });

    test('When a field holds JSON instead of a file then it is rejected', () {
      expect(issuesOf({'avatar': 'a.png'}), [
        'avatar: avatar must be an uploaded file',
      ]);
    });

    test('When a required file is missing then it is required', () {
      expect(issuesOf({}), hasLength(1));
    });
  });
}
