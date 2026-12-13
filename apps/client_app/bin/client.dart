import 'dart:convert';

import 'package:basic_app_contract/basic_app_contract.dart';

Future<void> main(List<String> args) async {
  final baseUrl = args.isNotEmpty ? args.first : 'http://127.0.0.1:3000';
  final title = args.length > 1 ? args[1] : 'Client app RPC smoke test';
  final accessToken = await _signIn(baseUrl);
  final transport = HttpRpcTransport(
    baseUrl: baseUrl,
    interceptors: const [BasicLoggerInterceptor()],
    bearerTokenProvider: () => accessToken,
  );
  // The server authorizes a WebSocket once, on upgrade. Browsers cannot send
  // upgrade headers, so a web client would put the token in the URL instead.
  final webSocket = await WebSocketRpcTransport.connect(
    Uri.parse(baseUrl.replaceFirst('http', 'ws')).resolve('/rpc/ws'),
    headers: {'authorization': 'Bearer $accessToken'},
  );
  final client = AppClient(
    transports: RpcClientTransports.split(
      unary: transport,
      streaming: webSocket,
    ),
  );

  try {
    final initialList = await client.todo.list();
    _printStep('todo.list (before)', initialList.toJson());

    final created = await client.todo.create(CreateTodoDto(title: title));
    _printStep('todo.create', created.toJson());

    final fetched = await client.todo.getById(GetTodoDto(id: created.id));
    _printStep('todo.getById', fetched.toJson());

    final updated = await client.todo.update(
      UpdateTodoDto(id: created.id, completed: true),
    );
    _printStep('todo.update', updated.toJson());

    final summary = await client.todoAnalysis.summary();
    _printStep('todoAnalysis.summary', summary.toJson());

    final streamedTodos = await client.todo.watch().toList();
    _printStep('todo.watch', [for (final todo in streamedTodos) todo.toJson()]);

    final deleted = await client.todo.delete(GetTodoDto(id: created.id));
    _printStep('todo.delete', deleted.toJson());

    final finalList = await client.todo.list();
    _printStep('todo.list (after)', finalList.toJson());

    print(
      'Listening for live todo changes. Create, update, or delete a todo '
      'through RPC/REST; press Ctrl+C to stop.',
    );
    await for (final change in client.todo.watchLive()) {
      _printStep('todo.watchLive (${change.type.name})', change.todo.toJson());
    }
  } on RpcException catch (error) {
    _printStep('rpc.error', {
      'error': {'code': error.code.wireName, 'message': error.message},
    });
  } finally {
    transport.close();
    await webSocket.close();
  }
}

const _demoEmail = 'client-app@example.com';
const _demoPassword = 'client-app-1';

/// Logs in as the demo user, creating it on the first run.
Future<String> _signIn(String baseUrl) async {
  final transport = HttpRpcTransport(baseUrl: baseUrl);
  final auth = AppClient(transports: RpcClientTransports.unary(transport)).auth;
  try {
    final session = await auth.login(
      const LoginDto(email: _demoEmail, password: _demoPassword),
    );
    _printStep('auth.login', {'tokenType': session.tokenType});
    return session.accessToken;
  } on RpcException catch (error) {
    if (error.code != RpcErrorCode.unauthorized) {
      rethrow;
    }
    final session = await auth.signUp(
      const SignUpDto(
        name: 'Client app',
        email: _demoEmail,
        password: _demoPassword,
      ),
    );
    _printStep('auth.signUp', {'tokenType': session.tokenType});
    return session.accessToken;
  } finally {
    transport.close();
  }
}

final class BasicLoggerInterceptor extends RpcInterceptor {
  const BasicLoggerInterceptor();

  @override
  Future<HttpRpcRequest> onRequest(HttpRpcRequest request) async {
    print(
      '[RPC] ${request.rpcRequest.method} -> ${request.method} ${request.uri}',
    );
    return request;
  }

  @override
  Future<HttpRpcResponse> onResponse(HttpRpcResponse response) async {
    print(
      '[RPC] ${response.request.rpcRequest.method} '
      '<- HTTP ${response.statusCode}',
    );
    return response;
  }

  @override
  Future<HttpRpcResponse> onError(
    Object error,
    StackTrace stackTrace,
    HttpRpcRequest request,
  ) async {
    print('[RPC] ${request.rpcRequest.method} <- ERROR: $error');
    Error.throwWithStackTrace(error, stackTrace);
  }
}

final JsonEncoder _encoder = const JsonEncoder.withIndent('  ');

void _printStep(String label, Object? payload) {
  print('$label:');
  print(_encoder.convert(payload));
}
