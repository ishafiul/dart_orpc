import 'package:dart_orpc/dart_orpc.dart';
import 'package:dart_orpc/testing.dart';
import 'package:orpc_starter/orpc_starter.dart';
import 'package:test/test.dart';

void main() {
  late AppClient client;

  setUp(() async {
    final app = await const AppModule().buildRpcApp();
    addTearDown(app.close);
    client = const AppModule().createClient(
      transports: RpcClientTransports.duplex(InMemoryRpcTransport(app)),
    );
  });

  test('hello.say greets the caller by name', () async {
    final greeting = await client.hello.say(const HelloInput(name: 'Dart'));

    expect(greeting.message, 'Hello, Dart!');
  });

  test('hello.say rejects a name that is too short', () async {
    await expectLater(
      client.hello.say(const HelloInput(name: 'D')),
      throwsA(
        isA<RpcException>().having(
          (error) => error.code,
          'code',
          RpcErrorCode.badRequest,
        ),
      ),
    );
  });
}
