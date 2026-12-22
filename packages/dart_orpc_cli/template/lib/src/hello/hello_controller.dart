import 'package:dart_orpc/dart_orpc.dart';
import 'package:orpc_starter/src/hello/hello_dtos.dart';
import 'package:orpc_starter/src/hello/hello_service.dart';

@Controller('hello')
final class HelloController {
  const HelloController(this.hello);

  final HelloService hello;

  @RpcMethod(
    name: 'say',
    path: RestMapping.get('/hello/:name'),
    description: 'Say hello to someone.',
    tags: ['hello'],
  )
  Future<Greeting> say(RpcContext _, @RpcInput() HelloInput input) async =>
      hello.greet(input.name);
}
