# Architecture

`dart_orpc` turns one contract (DTOs, controller annotations, modules) into an
RPC server, REST routes, an OpenAPI document and typed Dart clients. Code is
generated at build time; there is no runtime reflection.

## Components
| Package | Responsibility |
|---|---|
| `dart_orpc_annotations` | Public annotations. No dependencies. |
| `dart_orpc_core` | Procedures, registries, context, guards, errors, DTO schema metadata. |
| `dart_orpc_generator` | `build_runner` generators: DI wiring, procedure and REST registries, clients, the contract package. |
| `dart_orpc_http` | `POST /rpc`, REST and SSE dispatch, middleware, limits, server lifecycle. |
| `rust_http` | Native HTTP server with the `dart:io` `HttpServer` API: Rust owns sockets and parsing. No dart_orpc concepts. |
| `dart_orpc_websocket` | WebSocket server upgrade for `dart-orpc.v1`. |
| `dart_orpc_openapi` | OpenAPI and JSON Schema from the generated metadata. |
| `dart_orpc_client` | HTTP and WebSocket client transports. Browser-safe. |
| `dart_orpc_contract` | Browser-safe facade for DTOs and generated contract packages. |
| `dart_orpc_luthor` | Validation from Luthor schemas. |
| `dart_orpc_auth` | JWT and API-key guards, permissions. |
| `dart_orpc_logger` | Structured logs, traces, OTLP export. |
| `dart_orpc` | The runtime facade apps depend on. |
| `dart_orpc_cli` | `serve` and `watch`. |
| `dart_orpc_lints`, `strict_dart_lints` | Analyzer rules for apps. |

Dependencies point down to `core` and `annotations`; no cycles.

## Main flows
- Build: annotations and DTOs -> generator -> `.orpc.dart` (container,
  registries, client) and the contract package.
- Request: `rust_http` -> `dart_orpc_http` -> middleware -> route or procedure
  -> decode and validate -> guards -> handler -> encode. Errors become the RPC
  error envelope in one place.
- WebSocket and in-process calls run the same procedures through core.

## Rules
- Metadata is the single source for RPC, REST, OpenAPI and clients; if they
  diverge it is a bug.
- Controllers orchestrate; services hold business logic.
- `core` has no transport or server specifics.
- REST route templates follow one grammar, `RestRouteTemplate` in
  `dart_orpc_core` (pure Dart): whole-segment `:name` parameters with unique
  identifier names, a leading `/`, unencoded literals. The generator (as a
  build error), `RestRouteRegistry` (at construction) and OpenAPI path
  conversion all parse through it.
- Request bodies are checked in `dart_orpc_http` before decoding. A body
  needs a `Content-Type`. REST body routes (from procedure metadata) take JSON,
  and multipart only for an `@RpcInput` body. `/rpc` takes JSON or multipart.
  Anything else gets `415`. `RpcHttpApp` rejects cross-site browser requests
  (`Sec-Fetch-Site`, else `Origin` vs `Host`) with `403` before reading the
  body. By default this covers multipart only; `RpcHttpCsrfOptions` can cover
  every unsafe method. Exact CORS origins and `trustedOrigins` are trusted,
  `*` is not. OpenAPI lists `403` on multipart operations.
