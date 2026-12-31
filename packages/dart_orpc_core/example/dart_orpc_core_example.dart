import 'package:dart_orpc_core/dart_orpc_core.dart';

/// `dart_orpc_generator` writes this registry from your controllers. Every
/// transport dispatches its calls through one.
final procedures = RpcProcedureRegistry([
  RpcUnaryProcedure<String, String>(
    method: 'hello.say',
    metadata: const ProcedureMetadata(
      rpcMethod: 'hello.say',
      controllerNamespace: 'hello',
      methodName: 'say',
      outputTypeCode: 'String',
    ),
    decodeInput: (raw) => switch (raw) {
      final String name when name.isNotEmpty => name,
      _ => throw RpcException.badRequest('A name is required.'),
    },
    encodeOutput: (greeting) => greeting,
    handler: (context, name) => 'Hello, $name!',
  ),
]);

Future<void> main() async {
  final context = RpcContext(headers: const {});

  print(
    await procedures.dispatchUnary(
      context,
      const RpcRequest(method: 'hello.say', input: 'Dart'),
    ),
  );

  try {
    await procedures.dispatchUnary(
      context,
      const RpcRequest(method: 'hello.say', input: ''),
    );
  } on RpcException catch (error) {
    print('${error.code.wireName}: ${error.message}');
  }
}
