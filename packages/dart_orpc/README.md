# dart_orpc

**Write your API once in Dart. Get RPC, REST, live docs and typed clients.**

A contract-first backend framework with modules, dependency injection and validated DTOs, all wired at compile time and served by a Rust-backed HTTP server.

[Documentation](https://shafi.dev/dart-orpc) · [Quick start](https://shafi.dev/dart-orpc/quick-start) · [Showcase](https://shafi.dev/dart-orpc/showcase) · [Benchmarks](https://shafi.dev/dart-orpc/benchmarks) · [GitHub](https://github.com/ishafiul/dart_orpc)

![One annotated controller method goes through dart_orpc, which generates an RPC endpoint, a REST route, input validation, OpenAPI with live docs, and a typed client.](https://raw.githubusercontent.com/ishafiul/dart_orpc/main/.github/readme/one-contract-light.svg)

Change a field in a DTO and the routes, the docs and the clients all change with it. Dart code that still uses the old shape stops compiling.

## Create an app

You need Dart 3.14 or newer. You don't need Rust on macOS, Windows x64 or glibc Linux.

```sh
dart install dart_orpc_cli
dart_orpc create hello_app
cd hello_app
dart run bin/server.dart
```

Open <http://127.0.0.1:3000> for the app's page, or <http://127.0.0.1:3000/docs> for its interactive API docs.

## Define a procedure

A DTO describes and validates the input:

```dart
@Luthor(unknownKeys: .strict)
@freezed
abstract class HelloInput with _$HelloInput {
  const factory HelloInput({@HasMin(2) @HasMax(40) required String name}) =
      _HelloInput;

  factory HelloInput.fromJson(Map<String, dynamic> json) =>
      _$HelloInputFromJson(json);
}
```

A controller exposes the procedure, and a module wires it up:

```dart
@Controller('hello')
final class HelloController {
  const HelloController(this.hello);

  final HelloService hello;

  @RpcMethod(name: 'say', path: RestMapping.get('/hello/:name'))
  Future<Greeting> say(RpcContext _, @RpcInput() HelloInput input) async =>
      hello.greet(input.name);
}

@Module(controllers: [HelloController], providers: [HelloService])
final class HelloModule {
  const HelloModule();
}
```

After you change a controller, module or DTO, generate the code again:

```sh
dart run build_runner build
```

The same procedure now answers over REST and RPC:

```sh
curl http://127.0.0.1:3000/hello/Dart
# {"message":"Hello, Dart!"}

curl http://127.0.0.1:3000/rpc/hello.say -H 'content-type: application/json' -d '{"name":"Dart"}'
# {"data":{"message":"Hello, Dart!"}}
```

## Generate a client for another app

Inside the server app, such as in its tests, `const AppModule().createClient(...)` is already generated. For a separate Dart, Flutter or TypeScript app, add a `build.yaml` to the server and keep the builders you need:

```yaml
targets:
  $default:
    builders:
      # Dart and Flutter: a package in contract/
      dart_orpc_generator:dart_orpc_contract:
        options:
          package_name: hello_app_contract
          root_module: lib/src/app.dart
      # TypeScript: typescript/client.ts
      dart_orpc_generator:dart_orpc_typescript:
        options:
          root_module: lib/src/app.dart
```

Then build, and get the Dart package's dependencies:

```sh
dart run build_runner build
(cd contract && dart pub get)
```

**Dart or Flutter.** Depend on the generated package. It has no server code, so it also runs in browsers:

```yaml
dependencies:
  hello_app_contract:
    path: ../hello_app/contract
```

```dart
import 'package:hello_app_contract/hello_app_contract.dart';

Future<void> main() async {
  final http = HttpRpcTransport(baseUrl: 'http://127.0.0.1:3000');
  final api = AppClient(transports: RpcClientTransports.unary(http));

  final greeting = await api.hello.say(const HelloInput(name: 'Dart'));
  print(greeting.message); // Hello, Dart!

  http.close();
}
```

**TypeScript.** Import the generated file. It has no dependencies:

```ts
import { createClient } from './client.ts';

const api = createClient({ baseUrl: 'http://127.0.0.1:3000' });
const greeting = await api.hello.say({ name: 'TypeScript' });
```

A web page served from another origin also needs [CORS](https://shafi.dev/dart-orpc/handbook/cors) turned on in the server. See [all builder options](https://shafi.dev/dart-orpc/guides/code-generation#client-distribution) and the [client guide](https://shafi.dev/dart-orpc/handbook/client).

## What's in the box

| | |
| --- | --- |
| [Modules and DI](https://shafi.dev/dart-orpc/guides/modules-and-providers) | Constructor injection resolved at build time, with no reflection |
| [Streaming](https://shafi.dev/dart-orpc/guides/websocket-streaming) | Return a `Stream<T>` for WebSocket or [SSE](https://shafi.dev/dart-orpc/guides/rest-and-sse); client and two-way streams too |
| [Auth and guards](https://shafi.dev/dart-orpc/guides/auth-and-guards) | Guards, JWT, API keys and permissions |
| [Typed errors](https://shafi.dev/dart-orpc/guides/errors-and-context) | The same error codes and details in RPC, REST, OpenAPI and the clients |
| [Live API docs](https://shafi.dev/dart-orpc/guides/scalar-openapi) | OpenAPI 3.0.3 and a Scalar UI at `/docs` |
| [Logs and traces](https://shafi.dev/dart-orpc/guides/logging-and-tracing) | Structured logs, with OpenTelemetry export |
| [Testing](https://shafi.dev/dart-orpc/guides/testing) | Call the whole app through its typed client, with no server or network |

## Built with dart_orpc

[![Dart Kitchen: recipe cards with search and tags, and a live feed of new recipes](https://raw.githubusercontent.com/ishafiul/dart_orpc/main/doc/src/assets/showcase/dart-kitchen-home.png)](https://dart-kitchen-n2ukzw.craftiq.studio)

**Dart Kitchen**: recipe sharing in Flutter web, on the generated client, with a live feed over WebSocket. [Live app](https://dart-kitchen-n2ukzw.craftiq.studio) · [Source](https://github.com/ishafiul/dart_kitchen) · [How it's built](https://shafi.dev/dart-orpc/showcase/dart-kitchen)

**ShopChat**: a shop you run by chat, with an LLM agent behind JWT auth and roles. [Live app](https://shopchat-web-9u1i59.craftiq.studio) · [How it's built](https://shafi.dev/dart-orpc/showcase/chatshop)

## Benchmarks

![Requests per second on one CPU core: hyper 288,141; rust_http 278,150; Bun 267,440; dart_orpc 138,272; dart:io 56,126; Shelf 46,645; Dart Frog 37,288; Serverpod 33,436.](https://raw.githubusercontent.com/ishafiul/dart_orpc/main/.github/readme/benchmark-light.svg)

This measures framework overhead on a Hello World route, in Docker on one Apple Silicon Mac. A real app also spends time on its database and payloads. See the [method, latency and memory](https://shafi.dev/dart-orpc/benchmarks).

## Related packages

`dart_orpc` is the one import a server needs at runtime. These go with it:

| Package | Use it for |
| --- | --- |
| [`dart_orpc_generator`](https://pub.dev/packages/dart_orpc_generator) | Code generation, as a dev dependency |
| [`dart_orpc_cli`](https://pub.dev/packages/dart_orpc_cli) | `create`, `serve` and `watch` |
| [`dart_orpc_lints`](https://pub.dev/packages/dart_orpc_lints) | Architecture and contract lint rules |
| [`dart_orpc_contract`](https://pub.dev/packages/dart_orpc_contract) | The browser-safe runtime behind generated Dart clients |

## Status

dart_orpc is in prerelease (`0.1.0-dev`), so APIs can still change between versions. Report bugs and ask for features in the [issue tracker](https://github.com/ishafiul/dart_orpc/issues).
