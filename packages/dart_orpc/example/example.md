# A server with a typed client

One controller method becomes an RPC endpoint, a REST route, an entry in the
API docs and a method on a typed client.

The quickest way to get this app is `dart install dart_orpc_cli`, then
`dart_orpc create hello_app`. To add it to a project of your own:

```sh
dart pub add dart_orpc freezed_annotation json_annotation
dart pub add dev:build_runner dev:dart_orpc_generator dev:freezed \
  dev:json_serializable dev:luthor_generator
```

`lib/hello.dart` holds the contract and the code behind it:

```dart
import 'package:dart_orpc/dart_orpc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'hello.freezed.dart';
part 'hello.g.dart';

@luthor
@freezed
abstract class HelloInput with _$HelloInput {
  const factory HelloInput({@HasMin(2) @HasMax(40) required String name}) =
      _HelloInput;

  factory HelloInput.fromJson(Map<String, dynamic> json) =>
      _$HelloInputFromJson(json);
}

@luthor
@freezed
abstract class Greeting with _$Greeting {
  const factory Greeting({required String message}) = _Greeting;

  factory Greeting.fromJson(Map<String, dynamic> json) =>
      _$GreetingFromJson(json);
}

@Service()
final class HelloService {
  const HelloService();

  Greeting greet(String name) => Greeting(message: 'Hello, $name!');
}

@Controller('hello')
final class HelloController {
  const HelloController(this.hello);

  final HelloService hello;

  @RpcMethod(name: 'say', path: RestMapping.get('/hello/:name'))
  Future<Greeting> say(RpcContext _, @RpcInput() HelloInput input) async =>
      hello.greet(input.name);
}

@Module(controllers: [HelloController], providers: [HelloService])
final class AppModule {
  const AppModule();
}
```

Generate the code. Run this again after each change to the contract:

```sh
dart run build_runner build
```

`bin/server.dart` starts the app:

```dart
import 'package:dart_orpc/dart_orpc.dart';
import 'package:hello_app/hello.orpc.dart';

Future<void> main() async {
  final app = await const AppModule().buildRpcApp(
    openApi: const OpenApiDocumentOptions(title: 'Hello API'),
    observer: RpcLogger(),
  );
  await app.listen(3000);
}
```

With `dart run bin/server.dart` running, open `http://127.0.0.1:3000/docs` for
the API docs, or call the procedure over REST and RPC:

```sh
curl localhost:3000/hello/Dart
curl localhost:3000/rpc/hello.say -H 'content-type: application/json' -d '{"name":"Dart"}'
```

`bin/client.dart` calls it with the generated client:

```dart
import 'package:dart_orpc/dart_orpc.dart';
import 'package:hello_app/hello.orpc.dart';

Future<void> main() async {
  final http = HttpRpcTransport(baseUrl: 'http://127.0.0.1:3000');
  final client = const AppModule().createClient(
    transports: RpcClientTransports.duplex(http),
  );

  final greeting = await client.hello.say(const HelloInput(name: 'Dart'));
  print(greeting.message);
}
```

Input that breaks a rule, such as a one-letter name, is refused with
`BAD_REQUEST` before the controller runs.
