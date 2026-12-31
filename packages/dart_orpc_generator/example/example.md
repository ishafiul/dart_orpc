# Generate a module

Add the generator and `build_runner` to a `dart_orpc` app:

```sh
dart pub add dart_orpc
dart pub add dev:build_runner dev:dart_orpc_generator
```

Declare a controller and a module in `lib/clock.dart`:

```dart
import 'package:dart_orpc/dart_orpc.dart';

@Service()
final class ClockService {
  const ClockService();

  String now() => DateTime.now().toUtc().toIso8601String();
}

@Controller('clock')
final class ClockController {
  const ClockController(this.clock);

  final ClockService clock;

  @RpcMethod(name: 'now', path: RestMapping.get('/now'))
  Future<String> now() async => clock.now();
}

@Module(controllers: [ClockController], providers: [ClockService])
final class ClockModule {
  const ClockModule();
}
```

Run the build, and again after each change:

```sh
dart run build_runner build
```

It writes `lib/clock.orpc.dart`, which creates the providers in order, routes
RPC and REST calls, and has a typed client:

```dart
import 'package:clock_app/clock.orpc.dart';

Future<void> main() async {
  final app = await const ClockModule().buildRpcApp();
  await app.listen(3000);
}
```

Try it with `curl localhost:3000/now`.
