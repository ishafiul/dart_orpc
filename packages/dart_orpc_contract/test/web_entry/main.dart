// Compiled to JavaScript by web_compile_test.dart. It touches every transport
// so that dart2js has to compile them for the browser.
import 'package:dart_orpc_contract/dart_orpc_contract.dart';

Future<void> main() async {
  final http = HttpRpcTransport(
    baseUrl: 'http://127.0.0.1:3000',
    interceptors: const [RpcRetryInterceptor()],
  );
  final webSocket = await WebSocketRpcTransport.connect(
    Uri.parse('ws://127.0.0.1:3000/rpc/ws'),
  );
  final transports = RpcClientTransports.split(
    unary: http,
    streaming: webSocket,
  );
  final caller = RpcCaller(transports.requireUnary('demo.call'));
  try {
    await caller.call<Object?>(method: 'demo.call', decode: (json) => json);
  } on RpcException catch (error) {
    print('${error.code.wireName}: ${error.validationIssues.length}');
  }
}
