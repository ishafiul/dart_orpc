# orpc_starter

A [dart_orpc](https://shafi.dev/dart-orpc) server with one module, `hello`.

## Run it

```sh
dart run build_runner build
dart run bin/server.dart
```

| URL | What it is |
| --- | --- |
| <http://127.0.0.1:3000/> | The HTML page in `public/` |
| <http://127.0.0.1:3000/hello/Dart> | The `hello.say` procedure over REST |
| `POST /rpc/hello.say` | The same procedure over RPC |
| <http://127.0.0.1:3000/docs> | Interactive API docs |

To use another port, copy `.env.example` to `.env` and change `PORT`.

While you work, `dart run dart_orpc_cli:dart_orpc watch` regenerates code and restarts the server when you save.

## Check it

```sh
dart format .
dart analyze --fatal-infos
dart test
```

CI runs the same checks, and any lint issue fails it. [Strict Linting](https://shafi.dev/dart-orpc/guides/strict-linting) explains each rule.

Generated files (`*.orpc.dart`, `*.freezed.dart`, `*.g.dart`) aren't committed. Run `build_runner` after you clone, and after you change a controller, module or DTO.

## Where things are

```text
bin/server.dart          starts the server
lib/src/app.dart         the root module; add your modules here
lib/src/hello/           the hello module: controller, service and DTOs
public/                  files served as they are
test/                    tests, through the generated client
```

Next: [build a complete app](https://shafi.dev/dart-orpc/handbook).
