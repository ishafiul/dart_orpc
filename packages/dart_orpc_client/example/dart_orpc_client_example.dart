import 'package:dart_orpc_client/dart_orpc_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Generated clients make these calls for you, with typed input and output.
Future<void> main() async {
  final transport = HttpRpcTransport(
    baseUrl: 'https://api.example.com',
    // Answers without a server. Leave `client` out to call a real one.
    client: MockClient(
      (request) async => http.Response(
        '{"data":{"message":"Hello, Dart!"}}',
        200,
        headers: {'content-type': 'application/json'},
      ),
    ),
  );

  try {
    final message = await RpcCaller(transport).call<String>(
      method: 'hello.say',
      input: {'name': 'Dart'},
      options: const RpcCallOptions(timeout: Duration(seconds: 5)),
      decode: (json) => (json! as Map<String, Object?>)['message']! as String,
    );
    print(message);
  } on RpcClientException catch (error) {
    print('The call failed: ${error.kind.name}');
  }
}
