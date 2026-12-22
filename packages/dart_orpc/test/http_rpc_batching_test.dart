import 'package:dart_orpc/dart_orpc.dart';
import 'package:test/test.dart';

void main() {
  test('Given a batching client and server When calls start together then '
      'they reach the server as one request with separate results', () async {
    var requests = 0;
    final app = RpcHttpApp(
      procedures: RpcProcedureRegistry([
        RpcUnaryProcedure<Object?, Object?>(
          method: 'math.half',
          metadata: const ProcedureMetadata(
            rpcMethod: 'math.half',
            controllerNamespace: 'math',
            methodName: 'half',
            outputTypeCode: 'int',
          ),
          decodeInput: (rawInput) => rawInput,
          encodeOutput: (output) => output,
          handler: (_, input) async => switch (input) {
            final int value when value.isEven => value ~/ 2,
            _ => throw RpcException.notFound('No half.'),
          },
        ),
      ]),
      serverOptions: RpcHttpServerOptions(
        maxRpcBatchSize: 5,
        onComplete: (_) => requests++,
      ),
    );
    final server = await app.listen(0, hostname: '127.0.0.1');
    final transport = HttpRpcTransport(
      baseUrl: 'http://127.0.0.1:${server.port}',
      batching: const RpcBatchOptions(maxSize: 5),
    );
    addTearDown(() async {
      transport.close();
      await server.close();
    });

    Future<Object?> half(int input) =>
        transport.send(RpcRequest(method: 'math.half', input: input));
    final four = half(4);
    final three = half(3);
    final ten = half(10);

    await expectLater(
      three,
      throwsA(
        isA<RpcException>().having(
          (error) => error.code,
          'code',
          RpcErrorCode.notFound,
        ),
      ),
    );
    expect(await four, 2);
    expect(await ten, 5);
    await server.close();
    expect(requests, 1);
  });
}
