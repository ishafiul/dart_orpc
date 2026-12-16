import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_openapi/dart_orpc_openapi.dart';
import 'package:test/test.dart';

const _upload = DtoSchemaMetadata(
  name: 'UploadDto',
  fields: [
    DtoFieldMetadata(wireName: 'title', type: DtoStringType()),
    DtoFieldMetadata(
      wireName: 'avatar',
      type: DtoFileType(
        maxBytes: 10,
        contentTypes: ['image/png', 'image/jpeg'],
      ),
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
  group('Given a procedure whose input has files', () {
    late Map<String, Object?> document;

    setUp(() {
      document = createOpenApiDocument(
        title: 'Uploads',
        procedures: ProcedureMetadataRegistry([
          const ProcedureMetadata(
            rpcMethod: 'files.upload',
            controllerNamespace: 'files',
            methodName: 'upload',
            path: RestProcedureMetadata(method: 'POST', path: '/files'),
            inputTypeCode: 'UploadDto',
            outputTypeCode: 'String',
            parameters: [
              ProcedureParameterMetadata(
                parameterName: 'input',
                wireName: 'input',
                source: ProcedureParameterSourceKind.body,
                typeCode: 'UploadDto',
              ),
            ],
          ),
        ]),
        schemas: DtoSchemaRegistry(const [_upload]),
      );
    });

    Map<String, Object?> content() {
      final operation =
          ((document['paths']! as Map<String, Object?>)['/files']!
                  as Map<String, Object?>)['post']!
              as Map<String, Object?>;
      return (operation['requestBody']! as Map<String, Object?>)['content']!
          as Map<String, Object?>;
    }

    test('When the document is built then the body is multipart form data', () {
      expect(content().keys, ['multipart/form-data']);
    });

    test('When the document is built then the json part and each top-level file are parts', () {
      final multipart =
          content()['multipart/form-data']! as Map<String, Object?>;
      final schema = multipart['schema']! as Map<String, Object?>;
      final properties = schema['properties']! as Map<String, Object?>;

      final json = properties['json']! as Map<String, Object?>;
      expect(
        (json['properties']! as Map<String, Object?>)['avatar'],
        containsPair('nullable', true),
      );
      expect(schema['required'], ['json', '/avatar']);
      expect(properties.keys, ['json', '/avatar']);
      expect(properties['/avatar'], {'type': 'string', 'format': 'binary'});
      expect(schema['additionalProperties'], {
        'type': 'string',
        'format': 'binary',
      });
      expect(schema['description'], contains('`/attachments/0`'));
      expect(multipart['encoding'], {
        'json': {'contentType': 'application/json'},
        '/avatar': {'contentType': 'image/png, image/jpeg'},
      });
    });

    test(
      'When the component is built then a file field is a binary string',
      () {
        final components =
            (document['components']! as Map<String, Object?>)['schemas']!
                as Map<String, Object?>;
        final upload = components['UploadDto']! as Map<String, Object?>;

        expect((upload['properties']! as Map<String, Object?>)['avatar'], {
          'type': 'string',
          'format': 'binary',
        });
      },
    );
  });

  group('Given unguarded operations with and without files', () {
    late Map<String, Object?> paths;

    setUp(() {
      const note = DtoSchemaMetadata(
        name: 'NoteDto',
        fields: [DtoFieldMetadata(wireName: 'title', type: DtoStringType())],
      );
      final document = createOpenApiDocument(
        title: 'Uploads',
        procedures: ProcedureMetadataRegistry([
          const ProcedureMetadata(
            rpcMethod: 'files.upload',
            controllerNamespace: 'files',
            methodName: 'upload',
            path: RestProcedureMetadata(method: 'POST', path: '/files'),
            inputTypeCode: 'UploadDto',
            outputTypeCode: 'String',
            parameters: [
              ProcedureParameterMetadata(
                parameterName: 'input',
                wireName: 'input',
                source: ProcedureParameterSourceKind.body,
                typeCode: 'UploadDto',
              ),
            ],
          ),
          const ProcedureMetadata(
            rpcMethod: 'files.uploadRpc',
            controllerNamespace: 'files',
            methodName: 'uploadRpc',
            inputTypeCode: 'UploadDto?',
            outputTypeCode: 'String',
          ),
          const ProcedureMetadata(
            rpcMethod: 'notes.create',
            controllerNamespace: 'notes',
            methodName: 'create',
            path: RestProcedureMetadata(method: 'POST', path: '/notes'),
            inputTypeCode: 'NoteDto',
            outputTypeCode: 'String',
            parameters: [
              ProcedureParameterMetadata(
                parameterName: 'input',
                wireName: 'input',
                source: ProcedureParameterSourceKind.body,
                typeCode: 'NoteDto',
              ),
            ],
          ),
          const ProcedureMetadata(
            rpcMethod: 'notes.createRpc',
            controllerNamespace: 'notes',
            methodName: 'createRpc',
            inputTypeCode: 'NoteDto',
            outputTypeCode: 'String',
          ),
        ]),
        schemas: DtoSchemaRegistry(const [_upload, note]),
      );
      paths = document['paths']! as Map<String, Object?>;
    });

    Map<String, Object?> responses(String path) =>
        ((paths[path]! as Map<String, Object?>)['post']!
                as Map<String, Object?>)['responses']!
            as Map<String, Object?>;

    for (final path in ['/files', '/rpc/files.uploadRpc']) {
      test('When $path takes multipart then it lists 403 FORBIDDEN', () {
        expect(responses(path), contains('403'));
        expect(
          (responses(path)['403']! as Map<String, Object?>)['description'],
          'FORBIDDEN',
        );
        expect(responses(path), contains('415'));
      });
    }

    for (final path in ['/notes', '/rpc/notes.createRpc']) {
      test('When $path takes JSON then it lists no 403 but keeps 415', () {
        expect(responses(path), isNot(contains('403')));
        expect(responses(path), contains('415'));
      });
    }
  });
}
