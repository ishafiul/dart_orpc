<div align="center">

# dart_orpc

**Write your API once in Dart. Get RPC, REST, live docs and a typed client.**

A contract-first backend framework with modules, dependency injection and validated DTOs,<br>
all wired at compile time and served by a Rust-backed HTTP server.

[![pub package](https://img.shields.io/pub/v/dart_orpc?include_prereleases&label=pub.dev&color=007799)](https://pub.dev/packages/dart_orpc)
[![Documentation](https://img.shields.io/badge/docs-shafi.dev-007799)](https://shafi.dev/dart-orpc)
[![License: MIT](https://img.shields.io/badge/license-MIT-007799)](LICENSE)

[**Documentation**](https://shafi.dev/dart-orpc) ·
[**pub.dev**](https://pub.dev/packages/dart_orpc) ·
[**Quick start**](https://shafi.dev/dart-orpc/quick-start) ·
[**Showcase**](https://shafi.dev/dart-orpc/showcase) ·
[**Benchmarks**](https://shafi.dev/dart-orpc/benchmarks)

</div>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset=".github/readme/one-contract-dark.svg">
  <img alt="One annotated controller method goes through dart_orpc, which generates an RPC endpoint, a REST route, input validation, OpenAPI with live docs, and a typed client." src=".github/readme/one-contract-light.svg" width="100%">
</picture>

Change a field in a DTO and the routes, the docs and the client all change with it. Code that still uses the old shape stops compiling.

## Built with dart_orpc

Running live. Open one, then read how it's made.

<table>
  <tr>
    <td width="50%" valign="top">
      <a href="https://dart-kitchen-n2ukzw.craftiq.studio"><img src="doc/src/assets/showcase/dart-kitchen-home.png" alt="Dart Kitchen: recipe cards with search and tags, and a live feed of new recipes"></a>
      <h3>Dart Kitchen</h3>
      Recipe sharing in Flutter web, on the generated client, with a live feed over WebSocket.<br><br>
      <a href="https://dart-kitchen-n2ukzw.craftiq.studio"><b>Live app</b></a> ·
      <a href="https://github.com/ishafiul/dart_kitchen">Source</a> ·
      <a href="https://shafi.dev/dart-orpc/showcase/dart-kitchen">How it's built</a>
    </td>
    <td width="50%" valign="top">
      <a href="https://shopchat-web-9u1i59.craftiq.studio"><img src="doc/src/assets/showcase/chatshop-customer-chat.png" alt="ShopChat: a shopping assistant finds a speaker and shows it as a product card"></a>
      <h3>ShopChat</h3>
      A shop you run by chat. An LLM agent calls the same procedures as the buttons, behind JWT auth and roles.<br><br>
      <a href="https://shopchat-web-9u1i59.craftiq.studio"><b>Live app</b></a> ·
      <a href="https://shafi.dev/dart-orpc/showcase/chatshop">How it's built</a> (with demo logins)
    </td>
  </tr>
  <tr>
    <td valign="top">
      <a href="https://dart-kitchen-n2ukzw.craftiq.studio/docs/"><img src="doc/src/assets/showcase/dart-kitchen-openapi.png" alt="Interactive API docs for Dart Kitchen, with field constraints, a curl example and response codes"></a>
      <br><b>Dart Kitchen's API docs</b>, generated from its controllers. <a href="https://dart-kitchen-n2ukzw.craftiq.studio/docs/">Open them</a>
    </td>
    <td valign="top">
      <a href="https://shafi.dev/dart-orpc/showcase/chatshop"><img src="doc/src/assets/showcase/chatshop-admin-dashboard.png" alt="ShopChat's admin dashboard: today's orders and revenue, a seven-day chart and low-stock products"></a>
      <br><b>ShopChat's admin dashboard</b>, shown only to roles with permission.
    </td>
  </tr>
</table>

## Quick taste

You need Dart 3.11 or newer. You don't need Rust on macOS, Windows x64 or glibc Linux.

**1. Create an app**

```sh
dart pub global activate dart_orpc_cli
dart_orpc create hello_app && cd hello_app
dart pub add freezed_annotation json_annotation \
  dev:freezed dev:json_serializable dev:luthor_generator
```

**2. Write a procedure** in `lib/src/hello/hello_controller.dart`

```dart
import 'package:dart_orpc/dart_orpc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'hello_controller.freezed.dart';
part 'hello_controller.g.dart';

@Luthor()
@freezed
abstract class HelloInput with _$HelloInput {
  const factory HelloInput({@HasMin(2) required String name}) = _HelloInput;

  factory HelloInput.fromJson(Map<String, dynamic> json) =>
      _$HelloInputFromJson(json);
}

@Luthor()
@freezed
abstract class Greeting with _$Greeting {
  const factory Greeting({required String message}) = _Greeting;

  factory Greeting.fromJson(Map<String, dynamic> json) =>
      _$GreetingFromJson(json);
}

@Controller('hello')
final class HelloController {
  const HelloController();

  @RpcMethod(name: 'say', path: RestMapping.get('/hello/:name'))
  Future<Greeting> say(RpcContext _, @RpcInput() HelloInput input) async =>
      Greeting(message: 'Hello, ${input.name}!');
}
```

**3. Generate and run**

```sh
dart run build_runner build
dart run bin/server.dart
```

**4. Call it any way you like**

```sh
curl http://127.0.0.1:3000/hello/Dart
# {"message":"Hello, Dart!"}

curl http://127.0.0.1:3000/rpc/hello.say -H 'content-type: application/json' -d '{"name":"Dart"}'
# {"data":{"message":"Hello, Dart!"}}
```

```dart
final client = const AppModule().createClient(
  transports: RpcClientTransports.unary(
    HttpRpcTransport(baseUrl: 'http://127.0.0.1:3000'),
  ),
);
final greeting = await client.hello.say(HelloInput(name: 'Dart'));
```

Then open <http://127.0.0.1:3000/docs> for the interactive API docs.

**Next:** [build a complete app](https://shafi.dev/dart-orpc/handbook), step by step.

## Benchmarks

<picture>
  <source media="(prefers-color-scheme: dark)" srcset=".github/readme/benchmark-dark.svg">
  <img alt="Requests per second on one CPU core: hyper 288,141; rust_http 278,150; Bun 267,440; dart_orpc 138,272; dart:io 56,126; Shelf 46,645; Dart Frog 37,288; Serverpod 33,436." src=".github/readme/benchmark-light.svg" width="100%">
</picture>

dart_orpc handled **2.5× the requests of a bare `dart:io` server** and 3 to 4× those of the other Dart frameworks tested, with a 3 ms p99.

This measures framework overhead on a Hello World route, in Docker on one Apple Silicon Mac. A real app also spends time on its database and payloads. See the [method, latency and memory](https://shafi.dev/dart-orpc/benchmarks), or [run the suite](benchmarks/README.md).

## What's in the box

| | |
| --- | --- |
| **[Modules and DI](https://shafi.dev/dart-orpc/guides/modules-and-providers)** | Constructor injection resolved at build time, with no reflection |
| **[Streaming](https://shafi.dev/dart-orpc/guides/websocket-streaming)** | Return a `Stream<T>` for WebSocket or [SSE](https://shafi.dev/dart-orpc/guides/rest-and-sse); client and two-way streams too |
| **[Auth and guards](https://shafi.dev/dart-orpc/guides/auth-and-guards)** | Guards, JWT and role permissions |
| **[Typed errors](https://shafi.dev/dart-orpc/guides/errors-and-context)** | The same error codes and details in RPC, REST, OpenAPI and the client |
| **[Live API docs](https://shafi.dev/dart-orpc/guides/scalar-openapi)** | OpenAPI 3.0.3 and a Scalar UI at `/docs` |
| **[Logs and traces](https://shafi.dev/dart-orpc/guides/logging-and-tracing)** | Structured logs, with OpenTelemetry export |
| **[Testing](https://shafi.dev/dart-orpc/guides/testing)** | Call the whole app through its typed client, with no server or network |
| **[TypeScript client](doc/src/content/docs/handbook/client.mdx#typescript-clients)** | One dependency-free file; on `main`, coming in the next release |

## Packages

| Package | Use it for |
| --- | --- |
| [`dart_orpc`](https://pub.dev/packages/dart_orpc) | The server: one import for the whole runtime |
| [`dart_orpc_generator`](https://pub.dev/packages/dart_orpc_generator) | Code generation, as a dev dependency |
| [`dart_orpc_cli`](https://pub.dev/packages/dart_orpc_cli) | `create`, `serve` and `watch` |
| [`dart_orpc_contract`](https://pub.dev/packages/dart_orpc_contract) | Sharing DTOs and the client with browser and Flutter apps |
| [`dart_orpc_auth`](https://pub.dev/packages/dart_orpc_auth) | JWT and permission guards |
| [`dart_orpc_logger`](https://pub.dev/packages/dart_orpc_logger) | Logs and traces |
| [`dart_orpc_lints`](https://pub.dev/packages/dart_orpc_lints) | Architecture and contract lint rules |
| [`rust_http`](https://pub.dev/packages/rust_http) | The HTTP server on its own, as a `dart:io` `HttpServer` |

dart_orpc is in prerelease (`0.1.0-dev`), so APIs can still change between versions.

## Contributing

Bug reports, fixes, docs and ideas are all welcome.

1. [Open an issue](https://github.com/ishafiul/dart_orpc/issues) for a bug, or to discuss a feature before you build it.
2. Fork the repository, then set it up:

   ```sh
   dart pub get
   dart run melos run generate
   ```

3. Make your change with tests, check it, and open a pull request:

   ```sh
   dart run melos run analyze
   dart run melos run test
   ```

[CONTRIBUTING.md](CONTRIBUTING.md) has the full guide. Report security problems privately, as [SECURITY.md](SECURITY.md) explains.

## License

dart_orpc and all its packages are available under the [MIT License](LICENSE).
