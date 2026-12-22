import 'dart:convert';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:test/test.dart';

/// [method] with an `@RpcInput` of [inputType] and a REST body route.
ProcedureMetadata _metadata(String method, String inputType) =>
    ProcedureMetadata(
      rpcMethod: method,
      controllerNamespace: method.split('.').first,
      methodName: method.split('.').last,
      inputTypeCode: inputType,
      outputTypeCode: 'JsonObject',
      parameters: [
        ProcedureParameterMetadata(
          parameterName: 'input',
          wireName: 'input',
          source: ProcedureParameterSourceKind.body,
          typeCode: inputType,
        ),
      ],
    );

final _schemas = DtoSchemaRegistry(const [
  DtoSchemaMetadata(
    name: 'UploadDto',
    fields: [
      DtoFieldMetadata(wireName: 'title', type: DtoStringType()),
      DtoFieldMetadata(wireName: 'file', type: DtoFileType()),
    ],
  ),
  DtoSchemaMetadata(
    name: 'AlbumDto',
    fields: [
      DtoFieldMetadata(
        wireName: 'photos',
        type: DtoListType(DtoObjectType('UploadDto')),
      ),
    ],
  ),
  DtoSchemaMetadata(
    name: 'NoteDto',
    fields: [DtoFieldMetadata(wireName: 'title', type: DtoStringType())],
  ),
]);

void main() {
  late RpcHttpHandler handler;

  RpcHttpHandler build({DtoSchemaRegistry? dtoSchemas}) {
    final procedures = [
      ('files.upload', 'UploadDto', '/files'),
      ('files.album', 'AlbumDto', '/albums'),
      ('notes.create', 'NoteDto', '/notes'),
    ];
    return createRpcHttpHandler(
      dtoSchemas: dtoSchemas,
      procedures: RpcProcedureRegistry([
        for (final (method, type, _) in procedures)
          RpcUnaryProcedure<Object?, JsonObject>(
            method: method,
            metadata: _metadata(method, type),
            decodeInput: (rawInput) => rawInput,
            encodeOutput: (output) => output,
            handler: (_, _) => {'ok': true},
          ),
      ]),
      restRoutes: RestRouteRegistry([
        for (final (method, type, path) in procedures)
          RestUnaryRoute(
            method: 'POST',
            path: path,
            metadata: _metadata(method, type),
            handler: (_, _, _) => const RpcHttpResponse(statusCode: 204),
          ),
      ]),
    );
  }

  Future<int> postMultipart(String path, Object? json) async {
    final extracted = extractRpcFiles(json);
    final encoded = RpcMultipart.encode(extracted.json, extracted.files ?? {});
    final response = await handler(
      RpcHttpRequest(
        method: 'POST',
        path: path,
        bodyBytes: encoded.body,
        headers: {'content-type': encoded.contentType},
      ),
    );
    return response.statusCode;
  }

  final file = RpcFile(filename: 'a.txt', bytes: utf8.encode('a'));

  group('Given DTO schemas', () {
    setUp(() => handler = build(dtoSchemas: _schemas));

    test(
      'When an input holds a file Then REST and RPC take multipart',
      () async {
        final input = {'title': 'A', 'file': file};
        expect(await postMultipart('/files', input), 204);
        expect(await postMultipart('/rpc/files.upload', input), 200);
        expect(
          await postMultipart('/rpc', {
            'method': 'files.upload',
            'input': input,
          }),
          200,
        );
      },
    );

    test(
      'When an input holds a file in a nested DTO Then it takes multipart',
      () async {
        final input = {
          'photos': [
            {'title': 'A', 'file': file},
          ],
        };
        expect(await postMultipart('/albums', input), 204);
        expect(await postMultipart('/rpc/files.album', input), 200);
      },
    );

    test('When an input has no file Then multipart gets 415', () async {
      final input = {'title': 'A'};
      expect(await postMultipart('/notes', input), 415);
      expect(await postMultipart('/rpc/notes.create', input), 415);
      expect(
        await postMultipart('/rpc', {'method': 'notes.create', 'input': input}),
        415,
      );
    });

    test('When an input has no file Then JSON is still accepted', () async {
      final response = await handler(
        const RpcHttpRequest(
          method: 'POST',
          path: '/notes',
          body: '{"title":"A"}',
          headers: {'content-type': 'application/json'},
        ),
      );
      expect(response.statusCode, 204);
    });

    test('When multipart is refused Then the message says why', () async {
      final extracted = extractRpcFiles({'title': 'A'});
      final encoded = RpcMultipart.encode(extracted.json, {});
      final response = await handler(
        RpcHttpRequest(
          method: 'POST',
          path: '/rpc/notes.create',
          bodyBytes: encoded.body,
          headers: {'content-type': encoded.contentType},
        ),
      );
      expect(jsonDecode(response.body as String), {
        'error': {
          'code': 'UNSUPPORTED_MEDIA_TYPE',
          'message':
              'RPC method "notes.create" takes a JSON body: '
              'multipart/form-data is accepted only for inputs with files.',
        },
      });
    });
  });

  group('Given no DTO schemas', () {
    setUp(() => handler = build());

    test(
      'When an input has no file Then multipart is still accepted',
      () async {
        final input = {'title': 'A'};
        expect(await postMultipart('/notes', input), 204);
        expect(await postMultipart('/rpc/notes.create', input), 200);
      },
    );
  });
}
