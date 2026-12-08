# dart_orpc development tracker

This file is the source of truth for planned fixes, features, tests, and maintenance.
Update it whenever work is discovered, started, completed, deferred, or superseded.

Do not add release, package publication, or pub.dev tasks to this tracker.

## Ready

No ready items.
## Backlog

- [ ] **HTTP-006 · P2 · Feature:** Finish HTTP/2: stream request bodies to Dart,
  gzip on the helper thread, and WebSockets over HTTP/2 (RFC 8441).
- [ ] **OBS-001 · P1 · Feature:** Add structured logging and trace propagation
  (OpenTelemetry). Route metrics already exist via `RpcHttpMetricsOptions` and
  `onComplete`.
- [ ] **CLIENT-003 · P1 · Feature:** Add RPC batching.
- [ ] **HTTP-003 · P1 · Security:** Harden the custom HTTP implementation and expand
  security and edge-case coverage.
- [ ] **AUTH-001 · P1 · Feature:** Add JWT, session, and API-key authentication
  adapters.
- [ ] **TRANSPORT-001 · P1 · Feature:** Add multipart upload support.
- [ ] **TRANSPORT-004 · P2 · Feature:** Add opt-in WebSocket reconnection and
  resumable stream cursors.
- [ ] **TRANSPORT-005 · P2 · Feature:** Add a browser WebSocket client adapter.
- [ ] **TRANSPORT-006 · P2 · Feature:** Add client-streaming and bidirectional
  RPC after the server-streaming protocol has stabilized.
- [ ] **CLIENTGEN-001 · P1 · Feature:** Add non-Dart client generation.
- [ ] **CLIENTGEN-002 · P1 · Architecture:** Generate the Dart client and its DTO
  contracts into a server-free output so client apps no longer depend on the
  server package (today `AppClient` lives in the server's `app.orpc.dart`).
- [ ] **PKG-001 · P1 · Architecture:** Add a client-only facade without `dart:io`
  (for example `package:dart_orpc/client.dart`) so Flutter web can import it; the
  current facade re-exports `dart_orpc_http` and `dart_orpc_websocket`.
- [ ] **TRANSPORT-007 · P1 · Feature:** Add an SSE or HTTP-stream client transport
  that works on web; server streams are only consumable through the `dart:io`
  WebSocket transport.
- [ ] **ERR-003 · P1 · Feature:** Allow application-defined typed error codes beyond
  the closed `RpcErrorCode` enum.
- [ ] **ERR-005 · P2 · Feature:** Add typed error-detail classes that the generated
  client decodes from `error.details`, keyed by error code and designed together
  with ERR-003. Deferred from ERR-001
  ([#18](https://github.com/ishafiul/dart_orpc/issues/18)), which ships untyped
  `JsonObject` details on the same wire field.
- [ ] **DI-002 · P1 · Feature:** Support async provider factories.
- [ ] **DI-003 · P1 · Feature:** Add a provider initialization lifecycle hook to pair
  with `RpcDisposable`.
- [ ] **DI-004 · P1 · Feature:** Add provider overrides to generated app builders for
  tests.
- [ ] **OAPI-001 · P2 · Feature:** Document RPC-only procedures in OpenAPI; procedures
  without a REST mapping are currently omitted.
- [ ] **OAPI-002 · P2 · Feature:** Emit only the error responses each procedure can
  produce instead of every `RpcErrorCode`.
- [ ] **OAPI-003 · P2 · Feature:** Add operation summaries, deprecation, examples,
  and schema mappings for the remaining Luthor annotations to OpenAPI output:
  `@IsUrl`, `@IsIp`, `@IsCuid`, `@IsCuid2`, `@IsEmoji`, `@StartsWith`,
  `@EndsWith`, `@Contains`, and `@IsFile`.
- [ ] **GEN-003 · P2 · Feature:** Support enums, `DateTime`, and repeated list query
  parameters in REST path, query, and header bindings.
- [ ] **GEN-004 · P2 · Feature:** Support sealed-union and generic DTO outputs (for
  example `Paginated<T>`) and add pagination helpers.
- [ ] **CORE-002 · P2 · Feature:** Add procedure-level interceptors with access to
  procedure metadata.
## In progress

No items in progress.

## Blocked

No blocked items.

## Done

- [x] **HTTP-004 · P1 · Feature:** rust_http serves HTTP/2 with the `h2` crate
  driven by its event loop: over TLS through ALPN, and over plain TCP with
  prior knowledge (h2c). Handlers and dart_orpc need no changes.
- [x] **HTTP-005 · P1 · Feature:** HTTPS: rust_http serves TLS 1.2 and 1.3
  with rustls (`RustHttpServer.bindSecure`, `RustHttpTls`), and dart_orpc
  passes it through `RpcHttpApp.listen(tls:)` and
  `RpcHttpIsolateServer.start(tls:)`.
- [x] **QA-003 · P1 · Test:** `InMemoryRpcTransport` in
  `package:dart_orpc/testing.dart` runs the generated client against an app
  built with `buildRpcApp`, in the same isolate and without a socket, for
  unary and stream calls.
- [x] **SEC-001 · P1 · Feature:** The auth guide explains where each hook runs on
  each transport, the order of a call, and the model that covers every
  transport: authenticate and bind the caller in a guard, then authorize from
  that binding.
- [x] **ERR-004 · P1 · Feature:** `RpcHttpServerOptions.mapError` turns domain
  exceptions into `RpcException`s for HTTP RPC, REST, SSE and WebSocket
  calls; `toRpcException` applies the same rule elsewhere.
- [x] **CLIENT-002 · P1 · Feature:** `RpcRetryInterceptor` retries HTTP calls the
  server refused before running them (503, 429, honouring `Retry-After`) with
  `RetryPolicy` backoff; other retries need an explicit `retryIf`.
  `HttpRpcRequest.cancellation` lets interceptors stop with the call.
- [x] **BUG-008 · P1 · Fix:** A request waiting for its answer is cancelled when
  its client disconnects: rust_http tells Dart (`RequestGone`) and fails the
  response's `done`, which dart_orpc already turns into cancellation.
- [x] **CLIENT-004 · P2 · Feature:** `RpcClientException.kind`
  (`RpcClientErrorKind`) classifies client failures as connection, closed,
  encoding, invalid response, decoding or configuration, with the `cause`
  and HTTP `statusCode` when known, for the HTTP and WebSocket transports.
- [x] **DOC-001 · P2 · Documentation:** The README lists every workspace member
  and uses the repository's `melos run test` script, which runs one package at
  a time, instead of the built-in `melos test`.
- [x] **CLIENT-001 · P1 · Feature:** `RpcCallOptions.timeout` and
  `.cancellation` stop a call on every transport with `DEADLINE_EXCEEDED` or
  `CANCELLED`; `HttpRpcTransport` also aborts the request, and streams stop
  their subscription on cancellation.
- [x] **CORE-001 · P1 · Feature:** Guards attach typed values with
  `RpcGuardContext.bind`, which later guards and the handler read as context
  bindings over RPC, REST, SSE and WebSocket; `runRpcGuards` returns the
  guarded context. HTTP middleware attaches them through
  `RpcHttpRequest.bindings`.
- [x] **BUG-007 · P1 · Fix:** The `basic_app` `TodoPermissionGuard` fails closed.
  `BasicAppJwtAuthGuard` binds an `AuthUser` from the token's claims, tokens
  carry a `permissions` claim, and the permission guard refuses a call that
  requires permissions when no user is bound.
- [x] **PERF-001 · P2 · Performance:** Established performance baselines and
  regression tracking. The HTTP benchmark compares rust_http and dart_orpc
  against their newest releases on plaintext, headers, and the realistic
  catalog and checkout workloads
  ([#136](https://github.com/ishafiul/dart_orpc/pull/136),
  [#139](https://github.com/ishafiul/dart_orpc/pull/139)), fails a pull
  request that is more than 10% slower than the release or answers with
  errors, and keeps each main run's means in a history artifact.
- [x] **GEN-001 · P1 · Maintenance:** Refactored the generator into a
  maintainable architecture with regression coverage
  ([#1](https://github.com/ishafiul/dart_orpc/pull/1)), then moved dependency
  resolution into an analyzer-free DI layer
  ([#124](https://github.com/ishafiul/dart_orpc/pull/124)).
- [x] **ERR-002 · P1 · Feature:** Added structured validation issues
  (`path`, `code`, `message`) to `BAD_REQUEST` errors from luthor input
  validation and REST decoding across RPC, REST and WebSocket, with
  `RpcException.validationIssues` in both Dart clients and the issue shape in
  the OpenAPI `RpcErrorBody` schema
  ([#54](https://github.com/ishafiul/dart_orpc/issues/54), PRD
  [#96](https://github.com/ishafiul/dart_orpc/issues/96)).
- [x] **SEC-002 · P2 · Security:** Luthor output-validation failures now send a
  generic `INTERNAL_ERROR` and report an `RpcOutputValidationDiagnostic`
  through `onError` on HTTP RPC, REST, SSE and WebSocket. Delivered in ERR-002
  ([#105](https://github.com/ishafiul/dart_orpc/issues/105)).
- [x] **DEPS-001 · P1 · Maintenance:** Migrated to luthor and luthor_generator
  1.1, upgraded the toolchain, moved `basic_app` to Dart language 3.14, and
  switched OpenAPI to build-time DTO schema metadata. Updated the validation
  bridge, documented unknown-key modes, and completed the migration docs
  ([#61](https://github.com/ishafiul/dart_orpc/issues/61), PRD
  [#66](https://github.com/ishafiul/dart_orpc/issues/66)).
- [x] **ERR-001 · P1 · Feature:** Added a `details` payload to `RpcException` and
  the error envelope across RPC, REST, SSE, WebSocket, OpenAPI, and both clients
  ([#16](https://github.com/ishafiul/dart_orpc/issues/16), PRD
  [#21](https://github.com/ishafiul/dart_orpc/issues/21)).
- [x] **HTTP-002 · P2 · Feature:** Add rate-limiting support
  (`RpcHttpRateLimitOptions`, sliding-window limiter with tests).
- [x] **GEN-002 · P1 · Feature:** Support JSON-native scalar and `void` procedure
  outputs across generated RPC, REST, OpenAPI, and Dart clients.
- [x] **TRANSPORT-003 · P1 · Feature:** Add the versioned WebSocket unary and
  server-streaming transport with bounded output and lifecycle controls.
- [x] **TRANSPORT-002 · P1 · Feature:** Add typed server-streaming RPC and
  explicit REST/SSE derived from shared procedure metadata.
- [x] **HTTP-001 · P1 · Feature:** Add streaming HTTP bodies, request
  cancellation, connection draining, and graceful shutdown.
- [x] **DI-001 · P1 · Architecture:** Share each generated module container
  between its RPC and REST registries during application construction.
- [x] **BUG-006 · P1 · Fix:** Make workspace tests run without a globally installed
  Melos executable.
- [x] **QA-002 · P1 · Test:** Establish comprehensive generator regression coverage
  and enforce a minimum coverage threshold.
- [x] **QA-001 · P1 · Test:** Add an end-to-end generated server and client acceptance
  test covering HTTP RPC, REST, WebSocket RPC, SSE, OpenAPI, and shared guards.
- [x] **BUG-004 · P1 · Fix:** Reject duplicate RPC methods and REST routes during
  generation.
- [x] **BUG-005 · P1 · Fix:** Reject duplicate generated client namespaces.
- [x] **BUG-001 · P1 · Fix:** Fixed the CORS preflight response contract.
- [x] **BUG-002 · P1 · Fix:** Fixed static assets mounted at the root path.
- [x] **BUG-003 · P1 · Fix:** Aligned the generator guard test with the current
  generated guard contract.

## Pull requests

No open pull requests.
