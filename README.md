# dart_orpc

**An opinionated, contract-first backend framework for Dart.** Build structured backends with modules, controllers, services, validated DTOs, and compile-time dependency wiring. Define your API once to derive **RPC**, **REST/SSE**, **OpenAPI**, and a **typed Dart client** from the same annotations and DTOs. RPC is the source of truth; HTTP, WebSocket, REST/SSE, and docs are transport views of that contract.

## Documentation

Start with the [documentation site](https://shafi.dev/dart-orpc) or its source through `doc/`:

- [Build an App — step-by-step handbook](doc/src/content/docs/handbook/index.mdx)
- [Philosophy and core concepts](doc/src/content/docs/core-concepts.mdx)
- [Installation](doc/src/content/docs/installation.mdx) and [working quick start](doc/src/content/docs/quick-start.mdx)
- [Create a complete application](doc/src/content/docs/guides/create-an-app.mdx)
- [API reference](doc/src/content/docs/reference/index.mdx)
- [Modules and dependency injection](doc/src/content/docs/guides/modules-and-providers.mdx)
- [Authentication and guards](doc/src/content/docs/guides/auth-and-guards.mdx)
- [Server operations](doc/src/content/docs/guides/server-operations.mdx)
- [Good practices and tips](doc/src/content/docs/guides/practices-and-tips.mdx)
- [Testing](doc/src/content/docs/guides/testing.mdx) and [troubleshooting](doc/src/content/docs/guides/troubleshooting.mdx)

Docs describe the current source checkout. HTTP RPC uses `{method, input}` and `{data}` envelopes; OpenAPI output is 3.0.3. Prerelease package versions may differ.

## Why use it

- One module graph drives procedures, REST routes, OpenAPI schemas, and client stubs.
- Strongly typed inputs/outputs end-to-end (with Luthor-backed validation where configured).
- Unary RPC over HTTP or WebSocket and typed server streams over WebSocket or explicit REST/SSE.
- **Scalar** API reference UI out of the box (`/docs`), wired to live OpenAPI (`/openapi.json`).
- One server and port for HTTP RPC, REST, SSE, and opt-in WebSocket upgrades, served by the Rust-backed `rust_http` (Rust owns the sockets; handlers stay in Dart).

## What this repo contains

A Dart pub workspace (members listed in the root `pubspec.yaml`), with Melos for the scripts below:

- `packages/dart_orpc` — public runtime facade
- `packages/dart_orpc_contract` — browser-safe facade (annotations, core, validation, client transports) for DTOs and generated contract packages
- `packages/dart_orpc_annotations` — `@Module`, `@Controller`, `@RpcMethod`, `@RpcInput`, REST `RestMapping`, etc.
- `packages/dart_orpc_core` — envelopes, errors, registries
- `packages/dart_orpc_http` — `POST /rpc`, REST/SSE dispatch, streaming bodies, lifecycle, static files, health/metrics hooks
- `packages/rust_http` — the native HTTP/1.1 server under `dart_orpc_http`, with the `dart:io` `HttpServer` API
- `packages/dart_orpc_websocket` — `dart-orpc.v1` server upgrade handler; re-exports the client transport
- `packages/dart_orpc_openapi` — OpenAPI document + Scalar HTML helper
- `packages/dart_orpc_client` — unary/streaming transport capabilities, `HttpRpcTransport` and `WebSocketRpcTransport` (VM and browser)
- `packages/dart_orpc_luthor` — Luthor validation bridge for DTOs
- `packages/dart_orpc_logger` — structured logs and traces, with console and OpenTelemetry export
- `packages/dart_orpc_generator` — `build_runner` / `source_gen` codegen
- `packages/dart_orpc_cli` — `serve` and `watch` for apps
- `packages/dart_orpc_lints` — architecture and contract lint rules for dart_orpc apps
- `packages/strict_dart_lints` — strict analyzer presets and rules that `dart_orpc_lints` builds on
- `apps/basic_app` — todo + analysis example server (acceptance target)
- `apps/basic_app/contract` — basic_app's generated contract package: its DTOs and typed clients, without the server
- `apps/client_app` — tiny CLI that calls basic_app through its contract package
- `examples/flutter_web_client` — Flutter web app built from the contract package in CI (outside the Dart workspace)

## Quick taste: controller + REST + RPC

```dart
@Controller('todo')
final class TodoController {
  TodoController(this.todoService);
  final TodoService todoService;

  @RpcMethod(
    name: 'getById',
    path: RestMapping.get('/todos/:id'),
    description: 'Get a single todo by id.',
    tags: ['todo'],
  )
  Future<TodoResponseDto> getById(RpcContext _, @RpcInput() GetTodoDto input) {
    return todoService.getById(input.id);
  }
}
```

Same procedure is reachable as **`todo.getById`** over `POST /rpc` and as **`GET /todos/:id`** over REST.

## Server streaming with WebSocket and SSE

A typed `Stream<T>` is a server-streaming RPC procedure. Without a REST mapping it is WebSocket-only; `RestMapping.sse` explicitly adds a GET SSE view.

```dart
@RpcMethod(
  name: 'watch',
  path: RestMapping.sse('/todos/events'),
)
Stream<TodoResponseDto> watch(RpcContext context) async* {
  final snapshot = await todoService.list();
  for (final todo in snapshot.items) {
    context.cancellation.throwIfCancelled();
    yield todo;
  }
}
```

The generator derives all of these from that one declaration:

- WebSocket method `todo.watch` using subprotocol `dart-orpc.v1`
- `GET /todos/events` with `text/event-stream`
- `Stream<TodoResponseDto> watch()` on the generated Dart client
- OpenAPI SSE metadata including the event schema and terminal event names

`RestMapping.sse` is a `GET` route, so its input comes from the path, query and
headers. When the input belongs in a body (a chat message, a prompt) or the stream
acts rather than reads, use `RestMapping.ssePost`: input is the JSON body, like a
`POST` route, and the response streams as SSE. Proxies and access logs don't keep
the input, and HTTP clients without WebSocket (curl, `fetch`) can stream it.
Browsers' `EventSource` only sends `GET`, so read these routes with `fetch`.

```dart
@RpcMethod(name: 'send', path: RestMapping.ssePost('/chat/messages'))
Stream<ChatEventDto> send(RpcContext context, @RpcInput() SendMessageDto input) =>
    chat.send(context, input);
```

```sh
curl -N -X POST http://127.0.0.1:8080/chat/messages \
  -H 'content-type: application/json' -d '{"text":"hi"}'
```

The basic app also exposes the long-lived `todo.watchLive` WebSocket method and
`GET /todos/live-events` SSE route. Its generated
`Stream<TodoChangeResponseDto>` reports typed `created`, `updated`, and
`deleted` events after successful mutations.

Only unary and server-to-client streams are supported. Reconnection, replay, client streaming, bidirectional streaming, and browser clients are intentionally deferred.

## Module and HTTP app

```dart
@Module(imports: [TodoModule, TodoAnalysisModule])
final class AppModule {
  const AppModule();
}
```

```dart
final app = await const AppModule().buildRpcApp(
  openApi: const OpenApiDocumentOptions(
    title: 'Basic App API',
    description: 'Example todo API built with dart_orpc.',
  ),
  docs: const RpcHttpDocsOptions(
    title: 'Basic App Docs',
    basicAuth: RpcHttpBasicAuth(
      username: 'admin',
      password: 'secret',
      realm: 'Basic App Docs',
    ),
  ),
  webSocket: const RpcWebSocketServerOptions(),
);
final server = await app.listen(3000);

// Stop accepting work, drain active calls, then cancel at the deadline.
await server.close(gracePeriod: const Duration(seconds: 30));
```

See `apps/basic_app/bin/server.dart` for CORS, static assets, health, and metrics.

## Generated client

After codegen, your root module exposes `createClient`:

```dart
import 'package:basic_app/basic_app.dart';
import 'package:dart_orpc/dart_orpc.dart';

Future<void> main() async {
  final http = HttpRpcTransport(baseUrl: 'http://127.0.0.1:3000');
  final webSocket = await WebSocketRpcTransport.connect(
    Uri.parse('ws://127.0.0.1:3000/rpc/ws'),
  );
  final client = const AppModule().createClient(
    transports: RpcClientTransports.split(
      unary: http,
      streaming: webSocket,
    ),
  );

  final list = await client.todo.list();
  final one = await client.todo.getById(GetTodoDto(id: 1));
  await for (final todo in client.todo.watch()) {
    print(todo);
  }

  http.close();
  await webSocket.close();
}
```

Use `RpcClientTransports.duplex(webSocket)` to send both unary calls and streams over one socket.

### Server streams over HTTP

`HttpRpcTransport` also subscribes to server streams: it posts the call to the
RPC endpoint with `accept: text/event-stream`, and the server answers with
server-sent events (`data:` per event, then `event: dart-orpc-complete` or
`event: dart-orpc-error`). One transport then serves every unary and
server-stream procedure, with the same headers and bearer token:

```dart
final http = HttpRpcTransport(
  baseUrl: 'https://api.example.com',
  bearerTokenProvider: () => session.accessToken,
);
final client = AppClient(transports: RpcClientTransports.duplex(http));
await for (final todo in client.todo.watch()) {
  print(todo);
}
```

Use it in browsers, which can't send headers on a WebSocket upgrade, and
behind proxies that block WebSockets. Cancelling the subscription aborts the
request; the server notices on its next write, so keep
`sseHeartbeatInterval` on. Client-stream and bidirectional procedures still
need `WebSocketRpcTransport`, and HTTP interceptors see unary calls only.
Any HTTP client can call a stream the same way:

```bash
curl -N -X POST http://127.0.0.1:3000/rpc/todo.watch \
  -H 'accept: text/event-stream' -H 'content-type: application/json' -d '{}'
``` A generated method throws `RpcClientConfigurationException` when its required capability was not configured. The full split-transport flow lives in `apps/client_app/bin/client.dart`.

### RPC HTTP interceptors

`HttpRpcTransport` accepts transport-independent interceptors for authentication,
logging, retries, caching, and request or response transformation. Interceptors
run in list order for requests and reverse order for responses.

```dart
final class AuthInterceptor implements RpcInterceptorCore {
  const AuthInterceptor(this.token);

  final String token;

  @override
  Future<HttpRpcResponse> intercept(
    HttpRpcRequest request,
    HttpRpcHandler next,
  ) {
    return next.next(
      request.copyWith(
        headers: {
          ...request.headers,
          'authorization': 'Bearer $token',
        },
      ),
    );
  }
}

final transport = HttpRpcTransport(
  baseUrl: 'https://api.example.com',
  interceptors: [AuthInterceptor(token)],
);
```

An interceptor can inspect or replace the HTTP response after `next.next`, recover
from transport errors with `try`/`catch`, or short-circuit a request. RPC error envelopes
are parsed after the pipeline returns. Retry only operations whose duplicate effects
are understood, using bounded attempts and an application idempotency policy.

```dart
final class LoggingInterceptor extends RpcInterceptor {
  @override
  Future<HttpRpcRequest> onRequest(HttpRpcRequest request) async {
    print('RPC ${request.rpcRequest.method} started');
    return request;
  }

  @override
  Future<HttpRpcResponse> onResponse(HttpRpcResponse response) async {
    print('RPC completed with HTTP ${response.statusCode}');
    return response;
  }

  @override
  Future<HttpRpcResponse> onError(
    Object error,
    StackTrace stackTrace,
    HttpRpcRequest request,
  ) async {
    print('RPC ${request.rpcRequest.method} failed: $error');
    Error.throwWithStackTrace(error, stackTrace);
  }
}

final class RetryInterceptor implements RpcInterceptorCore {
  const RetryInterceptor({this.maxAttempts = 3});

  final int maxAttempts;

  @override
  Future<HttpRpcResponse> intercept(
    HttpRpcRequest request,
    HttpRpcHandler next,
  ) async {
    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      try {
        return await next.next(request);
      } catch (_) {
        if (attempt == maxAttempts) rethrow;
      }
    }
    throw StateError('Retry attempts exhausted');
  }
}
```

The same `try`/`catch` pattern can return a synthetic `HttpRpcResponse` to
recover from a failure, while returning one before `next.next` implements a
cache or other short-circuit behavior.

## Scalar docs and OpenAPI JSON

With `basic_app` running (default port **3000**):

| What | URL |
|------|-----|
| **Scalar** (interactive API reference) | [http://127.0.0.1:3000/docs](http://127.0.0.1:3000/docs) |
| **OpenAPI document** (JSON) | [http://127.0.0.1:3000/openapi.json](http://127.0.0.1:3000/openapi.json) |
| **RPC endpoint** | `POST http://127.0.0.1:3000/rpc` |
| **WebSocket RPC** | `ws://127.0.0.1:3000/rpc/ws` (`dart-orpc.v1`) |
| **Todo SSE example** | `GET http://127.0.0.1:3000/todos/events` |

The current sample server leaves docs Basic Auth wiring commented out. Enable `RpcHttpDocsOptions.basicAuth` explicitly to protect both docs and schema. Todo procedures use application-owned bearer authentication; obtain a token through signup/login before calling them. See the [authenticated example walkthrough](doc/src/content/docs/examples/todo-app.mdx).

**There is no checked-in `openapi.json` file** in the repo. The spec is **built in memory** from generated procedure metadata and served at **`/openapi.json`** while the server runs. Defaults for paths come from `RpcHttpDocsOptions` (`openApiPath`: `/openapi.json`, `docsPath`: `/docs`).

## Workspace commands

```sh
dart pub get
dart run melos run generate
dart run melos run analyze
dart run melos run test
dart run melos run format
dart run melos run dev:basic-app
dart run melos run serve:basic-app
dart run melos run run:client-app
```

Use `melos run test`, not the built-in `melos test`: the script runs one package at a time, because packages share the workspace's native-asset build output. CI runs `generate`, `analyze`, `test:uncovered`, `test:generator:coverage` and `test:runtime:coverage`.

CLI:

```sh
dart run dart_orpc_cli:dart_orpc serve --project apps/basic_app
dart run dart_orpc_cli:dart_orpc watch --project apps/basic_app
```

Global install from this repo:

```sh
dart pub global activate --source path packages/dart_orpc_cli
cd /path/to/dart_orpc_app
dart_orpc serve
dart_orpc watch
```

`serve` and `watch` require a valid `dart_orpc` app. `watch` needs `build_runner` and `dart_orpc_generator` in the target app.

## Security

Report vulnerabilities privately as described in [SECURITY.md](SECURITY.md). Before serving the internet, read the [Security guide](doc/src/content/docs/guides/security.mdx): it explains the threat model, when to put a reverse proxy in front of the native server, and the default of every limit and timeout.

## Source of truth

For product direction and architecture rules:

- `AGENTS.md`
- `dart_rpc_framework_prd.md`
