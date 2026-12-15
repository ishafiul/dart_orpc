import 'dart:convert';
import 'dart:io';

import 'package:basic_app/database/app_database.dart';
import 'package:basic_app/environment/app_env.dart';
import 'package:basic_app/modules/todo/todo_module.orpc.dart';
import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:dart_orpc/dart_orpc.dart';
import 'package:test/test.dart';

const _secret = 'upload-secret-of-at-least-32-bytes!!';

void main() {
  late RpcHttpServer server;
  late String token;
  late TodoClientRoot client;
  late int todoId;

  setUp(() async {
    final directory = Directory.systemTemp.createTempSync('basic-app-upload');
    addTearDown(() => directory.deleteSync(recursive: true));
    final database = AppDatabase.atPath('${directory.path}/todos.db');
    addTearDown(database.close);
    final env = AppEnv.fromMap({'JWT_SECRET': _secret});
    token = JWT(
      {
        'sub': 'upload-user',
        'permissions': ['todo.read', 'todo.write', 'tenant.active'],
      },
      issuer: env.jwtIssuer,
    ).sign(SecretKey(env.jwtSecret), expiresIn: env.jwtLifetime);
    final app = await const TodoModule().buildRpcApp(
      appDatabase: database,
      bindings: const RpcContextBindings.empty().withValue(appEnvKey, env),
    );
    addTearDown(app.close);
    server = await app.listen(
      0,
      hostname: InternetAddress.loopbackIPv4.address,
    );
    addTearDown(() => server.close(force: true));
    final transport = HttpRpcTransport(
      baseUrl: 'http://${server.address.address}:${server.port}',
      headers: {'authorization': 'Bearer $token'},
    );
    addTearDown(transport.close);
    client = const TodoModule().createClient(
      transports: RpcClientTransports.unary(transport),
    );
    todoId = (await client.todo.create(const CreateTodoDto(title: 'With file')))
        .id;
  });

  RpcFile file({int size = 4, String type = 'image/png'}) => RpcFile(
    filename: 'shot.png',
    bytes: List.filled(size, 7),
    contentType: type,
  );

  test('Given the generated client When it attaches a file Then the server receives it', () async {
    final attachment = await client.todo.attach(
      AttachTodoFileDto(id: todoId, file: file()),
    );

    expect(
      attachment,
      TodoAttachmentResponseDto(
        todoId: todoId,
        filename: 'shot.png',
        contentType: 'image/png',
        size: 4,
      ),
    );
  });

  test('Given a file over the size limit When it is attached Then validation fails with BAD_REQUEST', () {
    expect(
      client.todo.attach(
        AttachTodoFileDto(
          id: todoId,
          file: file(size: 512 * 1024 + 1),
        ),
      ),
      throwsA(
        isA<RpcException>()
            .having((error) => error.code, 'code', RpcErrorCode.badRequest)
            .having(
              (error) => '${error.details}',
              'details',
              contains('at most 524288 bytes'),
            ),
      ),
    );
  });

  test('Given a file of another media type When it is attached Then validation fails with BAD_REQUEST', () {
    expect(
      client.todo.attach(
        AttachTodoFileDto(
          id: todoId,
          file: file(type: 'application/zip'),
        ),
      ),
      throwsA(
        isA<RpcException>().having(
          (error) => error.code,
          'code',
          RpcErrorCode.badRequest,
        ),
      ),
    );
  });

  test('Given a REST client When it posts multipart to the attachments route Then the path id and file are bound', () async {
    final (:json, :files) = extractRpcFiles({
      'file': file(size: 2, type: 'text/plain'),
    });
    final encoded = RpcMultipart.encode(json, files!);
    final httpClient = HttpClient();
    addTearDown(() => httpClient.close(force: true));
    final request = await httpClient.postUrl(
      Uri.parse(
        'http://${server.address.address}:${server.port}/todos/$todoId/attachments',
      ),
    );
    request.headers
      ..set(HttpHeaders.authorizationHeader, 'Bearer $token')
      ..set(HttpHeaders.contentTypeHeader, encoded.contentType);
    request.add(encoded.body);
    final response = await request.close();
    final body = await response.transform(utf8.decoder).join();

    expect(response.statusCode, HttpStatus.ok, reason: body);
    expect(jsonDecode(body), {
      'todoId': todoId,
      'filename': 'shot.png',
      'contentType': 'text/plain',
      'size': 2,
    });
  });
}
