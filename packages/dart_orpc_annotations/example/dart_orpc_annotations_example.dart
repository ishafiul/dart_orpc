import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';

/// A service is created once per app and injected where it is needed.
@Service()
final class GreetingService {
  const GreetingService();

  String greet(String name) => 'Hello, $name!';
}

/// A controller exposes procedures. `greeting.say` answers over RPC, and over
/// REST at `GET /greetings/:name`.
@Controller('greeting')
final class GreetingController {
  const GreetingController(this.greetings);

  final GreetingService greetings;

  @RpcMethod(
    name: 'say',
    path: RestMapping.get('/greetings/:name'),
    summary: 'Greet someone by name.',
    tags: ['greeting'],
  )
  Future<String> say(@PathParam('name') String name) async =>
      greetings.greet(name);
}

/// A module lists what the generator wires together.
@Module(controllers: [GreetingController], providers: [GreetingService])
final class GreetingModule {
  const GreetingModule();
}

/// `dart_orpc_generator` reads these annotations at build time, so the classes
/// stay plain Dart that you can also call directly.
Future<void> main() async {
  const controller = GreetingController(GreetingService());
  print(await controller.say('Dart'));
}
