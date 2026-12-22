import 'package:dart_orpc/dart_orpc.dart';
import 'package:orpc_starter/src/hello/hello_dtos.dart';

String _helloTo(String name) => 'Hello, $name!';

@Service()
final class HelloService {
  const HelloService();

  Greeting greet(String name) => Greeting(message: _helloTo(name));
}
