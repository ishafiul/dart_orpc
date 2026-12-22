# AGENTS.md

## Mission

Build `dart_orpc`, a contract-first Dart framework that lets developers define API contracts once and generate:

- RPC endpoints
- Optional REST and SSE endpoints
- OpenAPI output
- Typed Dart clients, and optional TypeScript clients

The framework is RPC-first. REST and OpenAPI are derived views of the same contract, not separate sources of truth.

## Primary Source Material

- This file: product direction and architecture rules.
- [`TODO.md`](TODO.md): planned, active and finished work. Update it when work is discovered, started, completed or deferred.
- [`doc/src/content/docs`](doc/src/content/docs): documented behavior and public APIs. Start with `core-concepts.mdx` and `architecture.mdx`. Update these pages with the code.
- [`docs/prd`](docs/prd): approved specifications for individual features.

If the docs and the code disagree, check the tests and history to find which one is wrong, and fix it. Change this file only when the product direction or the architecture changes.

## Agent Memory

Use the shared LLM Wiki through the Personal Agent Memory MCP gateway as the sole durable project context layer.

- Project slug: `dart-orpc`.
- Retrieve bounded context with MCP before substantive work.
- Store durable project facts, decisions, invariants, milestones, gotchas, and current progress in `wiki/projects/dart-orpc/` through MCP.
- Keep canonical anchors in `overview.md`, `current-state.md`, and `instructions.md`; place focused material under `topics/` or `history/`.
- Do not create or maintain repo-local `.agent-memory/` records.
- Do not dump raw chat logs into memory. Compress conversations into reusable project knowledge.

## Product Principles

- Keep one source of truth: DTO schemas, controller annotations, and module definitions drive everything else.
- Favor compile-time generation over runtime reflection or dynamic registration.
- Preserve strong typing across server, validation, transport, OpenAPI, and generated client code.
- Keep the developer experience close to NestJS/oRPC concepts, but expressed in idiomatic Dart.
- Optimize for low boilerplate and predictable generated code.

## Current Scope

The original MVP is complete, and the framework has grown past it. It now covers:

- modules, controllers, providers and compile-time DI
- DTO validation and typed errors
- RPC over HTTP and WebSocket, REST and SSE, all from one contract
- server, client and bidirectional streams
- guards, authentication, middleware and procedure interceptors
- file uploads
- OpenAPI with Scalar docs
- generated Dart and TypeScript clients
- logging, tracing, health and metrics

Take new work from `TODO.md` or the user's request. Don't add features that neither asks for.

## Workspace Shape

This is a Dart pub workspace with Melos scripts, split into `packages/` and `apps/`.

Expose a single consumer-facing runtime package, `packages/dart_orpc`, that re-exports the stable public APIs from the internal runtime packages. Keep build-time generation in `dart_orpc_generator`.

Packages:

- `packages/dart_orpc_annotations`
  Public annotations such as `@Module`, `@Controller`, `@RpcMethod`, `@RpcInput`, `@PathParam`, `@QueryParam`, and `@Body`. `@PathParam`, `@QueryParam` and `@Body` make a procedure REST-only; use one `@RpcInput` DTO when it must also work over RPC and in the clients.
- `packages/dart_orpc_core`
  Core contracts and runtime types: metadata models, `RpcContext`, request/response envelopes, framework errors, registry interfaces, and app bootstrap abstractions.
- `packages/dart_orpc_generator`
  `source_gen` / `build_runner` generators that scan annotations and emit metadata registries, compile-time DI wiring, route bindings, OpenAPI artifacts, contract packages, and client code.
- `packages/dart_orpc_http`
  HTTP adapter for request handling, `/rpc`, REST endpoint exposure, error mapping, and docs wiring. It serves on `rust_http`.
- `packages/rust_http`
  Native HTTP/1.1 and HTTP/2 server implementing the `dart:io` `HttpServer` API: Rust owns the sockets and parses HTTP, handlers stay in Dart. Keep it free of dart_orpc concepts so it stays a swappable server under the adapter.
- `packages/dart_orpc_openapi`
  OpenAPI document generation and Scalar docs built from shared metadata, not independent controller parsing.
- `packages/dart_orpc_client`
  Client-side transport abstractions, generated client support, and the HTTP and WebSocket transports. Must stay browser-safe.
- `packages/dart_orpc_contract`
  Browser-safe facade (annotations, core, luthor, client) for DTOs and the contract packages `dart_orpc_generator` writes for client apps. `dart_orpc` re-exports it.
- `packages/dart_orpc_websocket`
  WebSocket server upgrade handler. Re-exports the client transport.
- `packages/dart_orpc_auth`
  JWT and API key guards, and permission checks.
- `packages/dart_orpc_logger`
  Structured logs and traces, with console and OpenTelemetry export.
- `packages/dart_orpc_luthor`
  Validation/schema bridge for DTOs and Luthor-generated schemas.
- `packages/dart_orpc_cli`
  The `create`, `serve` and `watch` commands.
- `packages/dart_orpc_lints`
  Architecture and contract lint rules for dart_orpc apps, built on `strict_dart_lints`.
- `packages/strict_dart_lints`
  Strict analyzer presets and rules. Keep it free of dart_orpc concepts.

`apps/basic_app` is the acceptance target for the framework. Keep it working, and extend it when a capability needs an end-to-end example. `apps/client_app` calls it through its generated contract package.

## Architecture Rules

- Controllers expose procedures and orchestrate application flow only.
- Services contain business logic.
- Repositories or infrastructure concerns must stay outside controllers.
- DTOs are API contracts; treat them as immutable and serializable.
- Validation must be schema-driven and automatic.
- REST routes, OpenAPI docs, and clients must be generated from the same metadata model used for RPC routing.
- Error handling must be centralized so RPC, REST, and OpenAPI stay aligned.
- The client transport abstraction must not depend on a specific HTTP library.
- Keep `annotations` and `core` dependency-light so the rest of the workspace can build on them cleanly.
- Do not hand-write duplicate registries or route tables when generators can derive them.

## Package Dependency Direction

Maintain a clean dependency flow:

- `annotations`, `core`, `rust_http` and `strict_dart_lints` depend on no other workspace package.
- `generator` can depend on `annotations` and `core`.
- `http`, `openapi`, `client`, `auth` and `luthor` build on `core`. `auth` also uses `annotations`, and `http` also uses `rust_http`.
- `websocket` and `logger` build on `core` and `http`; `websocket` also uses `client` and `rust_http`.
- `contract` may depend only on `annotations`, `core`, `luthor` and `client`, so it stays browser-safe.
- Apps should prefer the `dart_orpc` facade package for runtime APIs and depend on `dart_orpc_generator` only as a build-time tool.

Avoid cycles. If two packages need the same concept, move that concept into a lower-level package instead of crossing boundaries.

## Coding Constraints

- Avoid `dynamic` in public APIs unless the boundary is truly untyped.
- Prefer explicit typed abstractions over ad hoc maps in core runtime code.
- Generated code should be deterministic and easy to inspect.
- Never require manual route registration for annotated controllers in normal usage.
- Avoid runtime mirrors; prefer static analysis and generation.
- Keep framework extension points explicit. Hidden conventions are acceptable only when they reduce boilerplate without obscuring control flow.

## Testing Requirements

Every major capability needs automated coverage:

- unit tests for metadata extraction and validation behavior
- unit tests for error mapping and request/response envelopes
- integration tests for `POST /rpc`
- integration tests for REST endpoint generation
- integration tests for streams over WebSocket and SSE
- snapshot or golden-style verification for generated OpenAPI and client output where practical
- end-to-end coverage in `apps/basic_app` for user-facing capabilities

If RPC, REST, OpenAPI, and client outputs ever diverge, treat that as a framework bug.

## Decision Heuristics For Agents

When multiple designs are possible:

- choose compile-time generation over runtime discovery
- choose shared metadata over duplicated configuration
- choose clear public APIs over clever abstractions
- choose adapter isolation over leaking transport or server specifics into core
- choose finishing and hardening what exists over adding breadth

## Non-Goals

Do not turn this into:

- a generic MVC framework
- a reflection-heavy runtime container
- a REST-first framework with optional RPC
- a codebase where OpenAPI or client generation is maintained separately from server contracts

The core bet is one contract model powering multiple outputs.

## Acceptance

A change is ready when the same contract still works through every view it touches. For a unary procedure with a REST mapping, such as `todo.getById` in `apps/basic_app`, that means:

- `POST /rpc` calls it
- its REST route calls it, with the same validation and errors
- the OpenAPI document describes it
- the generated clients call it with typed inputs and outputs

Then run `dart run melos run generate`, `analyze` and `test`, as described in [CONTRIBUTING.md](CONTRIBUTING.md).
