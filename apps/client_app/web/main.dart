// A browser entry point that uses only the generated contract package.
// test/web_compile_test.dart compiles it to JavaScript, so a contract package
// that reaches dart:io or dart:ffi fails the tests.
import 'package:basic_app_contract/basic_app_contract.dart';

Future<void> main() async {
  const baseUrl = 'http://127.0.0.1:3000';
  final http = HttpRpcTransport(
    baseUrl: baseUrl,
    interceptors: const [RpcRetryInterceptor()],
  );
  // Browsers can't send WebSocket upgrade headers, so streams that need a
  // bearer token go over HTTP too: one transport for every call.
  final client = AppClient(transports: RpcClientTransports.duplex(http));
  final cancellation = RpcCancellationSource();
  try {
    final session = await client.auth.login(
      const LoginDto(email: 'client-app@example.com', password: 'client-app-1'),
    );
    final todos = await client.todo.list(
      options: RpcCallOptions(bearerToken: session.accessToken),
    );
    print(todos.items.length);
    await for (final change in client.todo.watchLive(
      options: RpcCallOptions(cancellation: cancellation.signal),
    )) {
      print(change.type.name);
      cancellation.cancel();
    }
  } on RpcException catch (error) {
    print('${error.code.wireName}: ${error.validationIssues.length}');
  } finally {
    http.close();
  }
}
