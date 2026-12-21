# dart_orpc development tracker

This file is the source of truth for planned fixes, features, tests, and maintenance.
Update it whenever work is discovered, started, completed, deferred, or superseded.

Do not add release, package publication, or pub.dev tasks to this tracker.

## Ready

Polish: gaps in the basics (routing, request decoding, errors, OpenAPI)
found in an audit of the request path on 2026-12-16. Feature work is
complete; fix these first. Highest priority first.

- [x] **GEN-009 · P1 · Bug:** The generator and the runtime parse route
  templates differently. The generator finds parameters with
  `:([A-Za-z_][A-Za-z0-9_]*)` anywhere in the path; `RestRouteRegistry`
  takes the whole segment after `:` as the name. `RestMapping.get('/a/:id?')`
  binds `id` at build time but the router hands over `id?`, so every request
  fails with `required`. The registry also accepts `/a/:id/b/:id` (the last
  one wins), `/a/:` (an empty name), and `/a/{id}` or `/a/*` (silently
  literal). Define one template grammar in core and enforce it in the
  generator (as a build error with a hint), `RestRouteRegistry` and the
  OpenAPI path conversion: one parameter per whole segment, a valid
  identifier, unique names, a leading `/`, and no percent escapes in literal
  segments (request paths are matched decoded).
- [x] **SEC-003 · P1 · Security:** REST routes never checked `Content-Type`,
  and `POST /rpc` accepted a body with no `Content-Type` and cross-site
  multipart, so cookie-authenticated apps were open to CSRF. Now a REST body
  route (from procedure metadata) takes a JSON media type, and multipart only
  for an `@RpcInput` body; every body needs a `Content-Type`; anything else is
  `415`, before guards and decoding. `RpcHttpApp` rejects cross-site browser
  requests (`Sec-Fetch-Site`, else `Origin` against `Host`) with `403` before
  reading the body: multipart only by default, every unsafe method with
  `RpcHttpCsrfOptions(protectAllUnsafeMethods: true)`. Exact CORS origins and
  `trustedOrigins` are trusted, `*` is not. OpenAPI lists `403` on multipart
  operations.
- [x] **OAPI-005 · P2 · Bug:** Query and header parameters bound from DTO
  fields were documented from their Dart type alone, so `TodoPageQueryDto`'s
  `@HasMin(1) @HasMax(100) @Default(20) int limit` was a required bare
  `{"type": "integer"}`, and REST rejected a request without it. Now
  `ProcedureParameterMetadata` carries `required`, the field's
  `DtoFieldConstraints` and its `defaultValue`, and `DtoFieldMetadata` its
  `defaultValue` (from `@Default`, `JsonKey(defaultValue:)` or a constructor
  default, when it is a JSON literal). OpenAPI parameters and DTO schemas
  document them, and a DTO field the DTO lets input omit may be absent from
  the query or headers.
- [x] **OAPI-006 · P2 · DX:** `JsonSchemaGenerator` turned a type code it
  didn't know (a DTO missing from the registry) into `{"type": "object"}`
  without a word. That hid GEN-008. `JsonSchemaGenerator(strict: true)` now
  throws an `ArgumentError` naming the type code, and in the OpenAPI style
  also for a DTO field referring to a missing component.
  `OpenApiDocumentOptions(strictSchemas: true)` builds the generated document
  that way, and basic_app's golden test builds it strictly. The default stays
  lenient, because an output DTO without `@luthor` is valid and has no
  schema. `JsonObject` and `Null` are now known type codes.
- [x] **ERR-006 · P2 · Bug:** Error answers weren't all the envelope. An
  unmatched path answered `404` with `text/plain` `Not Found`, and every
  `405` carried the code `BAD_REQUEST`. Now `RpcErrorCode.methodNotAllowed`
  (`METHOD_NOT_ALLOWED`, 405) and `RpcException.methodNotAllowed` exist,
  and every 405 (RPC, REST, OpenAPI, docs, health, metrics, static) uses it
  with an `Allow` header. Unmatched paths, disabled OpenAPI and docs paths,
  and missing static assets answer a `NOT_FOUND` envelope. Clients decode
  both as `RpcException`; a client with a wrong base URL gets `NOT_FOUND`.
  OpenAPI's `RpcErrorBody.code` lists the built-in codes, and every
  operation's `default` response names both answers.
- [x] **HTTP-010 · P2 · Bug:** REST value codecs were looser than they said.
  `GET /d/NaN` answered `500`, `int` accepted `0x1F` and `+42`, and a scalar
  query parameter sent twice silently took the last value. Now a `double`
  takes only a finite JSON-number spelling, an `int` only a decimal integer
  in range, and a repeated scalar query parameter is a `BAD_REQUEST`, for
  DTO field bindings too. Generated routes read scalars with
  `lookupRestQueryParameter`.
- [x] **HTTP-011 · P2 · Bug:** `DateTime` path, query and header values
  without an offset were read in the server's local time zone, so the same
  request meant a different instant on another server, and
  `DateTime.tryParse` accepted forms OpenAPI's `date-time` (RFC 3339) does
  not: `2026-01-31`, `20260131`, `2026-01-31 09:30`. `RestValueCodec.dateTime`
  and `dateTimeText` now take only an RFC 3339 date-time with seconds and an
  offset or `Z`, reject days and times that do not exist, and the
  `BAD_REQUEST` message says so.
- [x] **HTTP-012 · P3 · Bug:** Without CORS, `OPTIONS` on a REST route
  answered `405` and `Allow` left `OPTIONS` out. `OPTIONS` on a REST path
  now answers `204` with the path's `Allow`, which lists `OPTIONS` (and
  `HEAD` with `GET`) in every REST `405` too (RFC 9110 §9.3.7). A route
  that takes `OPTIONS` itself still answers it.
- [x] **OAPI-007 · P3 · DX:** `int` was documented as `integer` with no
  `format: int64`, and nothing warned that the browser-safe contract loses
  precision above 2^53 on Flutter web, where `int` is a JS number. OpenAPI
  now writes `format: int64` for every `int` (JSON Schema styles leave it
  out), and the `dart_orpc_contract` README and the monorepo handbook
  describe the limit.
- [x] **OAPI-008 · P3 · Bug:** OpenAPI path keys could collide in ways the
  router treats as one path. `GET /items/:id` and `POST /items/:itemId`
  became `/items/{id}` and `/items/{itemId}`, which OpenAPI 3 treats as the
  same templated path (an invalid document), and `/items/:id` and
  `/items/:id/` got two keys for one route shape. Path keys now drop empty
  segments (`RestRouteTemplate.openApiPath`, with the new `shape`), the
  generator fails the build for routes of one shape with different
  parameter names and counts `//` like the router when finding duplicates,
  and `createOpenApiDocument` throws for both.

Security of the custom HTTP server (`rust_http`), from an audit on
2026-12-16 that replaces the old catch-all HTTP-003. What held up:
HTTP/1.1 framing refuses every smuggling vector tried (duplicate or listed
`Content-Length`, CL with TE, TE twice or on HTTP/1.0, `Transfer-Encoding :`,
obs-fold, chunk size overflow, NUL or CR in values). Pipelined requests and a
body followed by a smuggled request are framed correctly. Header values with
CR/LF can't split a response, the head has a fixed 30 s deadline, the h2,
rustls and httparse crates are current, TLS uses rustls safe defaults, and
prebuilt binaries are pinned by SHA-256.

- [ ] **SEC-004 · P1 · Security:** HTTP/2 request bodies have no timeout
  and are buffered whole. A stream whose body never finishes stays open
  forever, and so does its connection: `expire` only closes connections
  with no requests, and `body_timeout` is never applied in `h2.rs`. Each
  connection may hold 128 streams, each buffering up to the body limit (1 MiB
  in dart_orpc, 100 MiB in rust_http, no limit with
  `maxRequestBodyBytes: null`). A few connections can pin gigabytes. Apply
  the body timeout per stream (`RST_STREAM` or `408`), cap the bytes a
  connection buffers, and add a test that stalls a stream. Found by reading
  the code; confirm with the test first.
- [ ] **SEC-005 · P1 · Security:** Nothing bounds a slow request body or
  the number of connections. The body timeout restarts on every byte
  (dart_orpc passes 121 s), so one byte every two minutes holds a connection
  for as long as the body limit allows (a slow-POST attack). `maxConnections`
  defaults to unlimited, so a few clients doing this run the process out of
  file descriptors. Add a total body deadline or a minimum transfer rate,
  and a default connection cap, and document both.
- [ ] **SEC-006 · P1 · Security:** A Rust panic kills the whole Dart
  process. Release builds use `panic = "abort"` and nothing catches a panic
  per connection, so any reachable panic is a remote crash. Fuzzing covers
  only head parsing and chunked bodies, for 60 s per pull request. Add fuzz
  targets for the HTTP/1.1 connection state machine (pipelining, bodies,
  upgrades), the h2 glue, WebSocket frames and response records, and run
  them for longer on a schedule. Consider unwinding per connection so a
  panic drops one connection instead of the server.
- [ ] **SEC-007 · P2 · Security:** rust_http accepts requests RFC 9112
  says to refuse. An HTTP/1.1 request without `Host`, or with two, gets
  `200`; `dart:io` refuses a duplicate `Host`, and any handler calling
  `headers.value('host')` throws on one. `CONNECT a:443` and `OPTIONS *`
  reach handlers (the first one as path `443`). Methods aren't checked for
  case: `get` reaches Dart, and dart_orpc's router uppercases it into a
  `GET` match, though methods are case-sensitive. Refuse all of these with
  `400` (or `405`/`501`) in Rust.
- [ ] **SEC-008 · P2 · Security:** dart_orpc's WebSocket
  `maxFrameBytes` (1 MiB) never reaches `RustWebSocket.upgrade`, so
  rust_http accepts and buffers messages up to its own 16 MiB default before
  Dart refuses them. Pass the limit through as `maxMessageSize`.
- [ ] **SEC-009 · P2 · Security:** The rate limiter can be used to lock
  everyone out. It is keyed by peer address, and once `maxKeys` identities
  are tracked it refuses every new one. One client with an IPv6 /64 can
  fill the table, and then no new client gets in. Key IPv6 peers by /64,
  drop keys whose window has passed, and evict idle keys instead of refusing
  new ones.
- [ ] **SEC-010 · P2 · Security:** Nothing checks the supply chain: no
  `cargo audit` or `cargo deny`, and no Dependabot for Cargo, pub or
  Actions. Add a scheduled RustSec audit, `cargo deny` (advisories,
  licenses, sources) and Dependabot.
- [ ] **SEC-011 · P2 · Documentation:** There is no `SECURITY.md` (how to
  report a vulnerability) and no threat model saying whether rust_http may
  face the internet directly or belongs behind a reverse proxy. Add both,
  plus a table of the security-relevant defaults (body, head and connection
  limits, timeouts).
- [ ] **SEC-012 · P3 · Security:** Small hardening items. The default
  response headers include `x-xss-protection: 1; mode=block`, which is
  deprecated and can cause XS-Leaks (set `0` or drop it). Heads accept bare
  LF line endings while chunk lines refuse them; refuse both. The HTTP/2
  path gives the multipart body limit to any type that starts with
  `multipart/form-data`, where HTTP/1.1 compares the whole type.
- [ ] **SEC-013 · P2 · Security:** WebSocket upgrades have no `Origin`
  check, so a page on another site can open a WebSocket with the user's
  cookies (cross-site WebSocket hijacking). Check the upgrade's `Origin`
  against the same trusted origins as the HTTP CSRF check
  (`RpcHttpCsrfOptions`, exact CORS origins). Found in SEC-003.
- [ ] **TEST-001 · P2 · Test:** `dart test --coverage` of `dart_orpc_http`
  (as `test:runtime:coverage` runs it) fails about one run in 20, on `main`
  too: a random test file fails to load with "Connection closed before full
  header was received, uri = http://127.0.0.1:<port>/<token>=/ws", the test
  runner's VM-service connection. Find whether rust_http or the runner
  closes it, and fix it, so the checks stop going RED at random. Found in
  SEC-003.
- [ ] **OAPI-009 · P3 · Bug:** The runtime accepts `multipart/form-data` for
  any `@RpcInput` REST body route and any RPC call, but OpenAPI documents
  multipart (and the CSRF `403`) only for inputs that hold files. Either limit
  multipart to procedures whose input has files, or document it everywhere it
  is accepted. Found in SEC-003.

## Backlog

- [ ] **GEN-007 · P2 · DX:** Generated `.orpc.dart` libraries import a
  provider type from the library that declares it, even when that is under
  another package's `lib/src/` (ShopChat's `LlmClient` comes in as
  `package:agent_harness/src/llm/llm_client.dart`). Prefer the public
  library the module itself imported the type through, so generated code
  doesn't depend on another package's private layout.
- [ ] **HTTP-006 · P2 · Feature:** Finish HTTP/2: stream request bodies to Dart,
  gzip on the helper thread, and WebSockets over HTTP/2 (RFC 8441).
- [ ] **CLIENT-003 · P1 · Feature:** Add RPC batching.
- [ ] **CLIENTGEN-001 · P1 · Feature:** Add non-Dart client generation.
- [ ] **HTTP-009 · P2 · Fix:** On the `dart:io` backend, an SSE response (REST
  or RPC) notices a client that went away only on its next write, so with
  `sseHeartbeatInterval: Duration.zero` a quiet stream whose client left is
  never cancelled. Cancel it when the connection closes, as rust_http does
  (BUG-008). Found while adding TRANSPORT-007.
- [ ] **OAPI-003 · P2 · Feature:** Add operation summaries, deprecation, examples,
  and schema mappings for the remaining Luthor annotations to OpenAPI output:
  `@IsUrl`, `@IsIp`, `@IsCuid`, `@IsCuid2`, `@IsEmoji`, `@StartsWith`,
  `@EndsWith`, `@Contains`, and `@IsFile`.
- [ ] **CORE-002 · P2 · Feature:** Add procedure-level interceptors with access to
  procedure metadata.
- [ ] **AUTH-003 · P1 · Feature:** Authenticate browser WebSocket connections.
  Browsers can't send handshake headers, and `RpcContext` doesn't expose the
  upgrade URL's query, so `JwtAuthGuard` can't read a token on a WebSocket
  call from Flutter web. Add a supported way (a query credential source fed
  from the upgrade request, or an auth frame after connecting) that keeps the
  token out of access logs. Found while designing ShopChat's web client.
- [ ] **AUTH-004 · P2 · Feature:** An optional-auth mode for `JwtAuthGuard`
  and `ApiKeyAuthGuard`: bind the principal when a valid credential is sent,
  continue anonymously when none is, and still reject a bad one. ShopChat
  needed separate `admin*` procedures because a public procedure can't tell
  whether a staff member is calling.
- [ ] **AUTH-005 · P2 · DX:** A JWT signer to pair with `JwtVerifier.hmac`
  (claims, `exp`/`iat`/`iss`, HS256), so apps that verify with
  `dart_orpc_auth` don't need `dart_jsonwebtoken` only to issue tokens.
- [ ] **CORE-005 · P3 · DX:** `EnvReader` helpers for optional strings and
  booleans (`optionalString`, `boolean(name, fallback:)`); ShopChat's config
  parses `DEMO_MODE` and `TRUST_PROXY` by hand.

## In progress

No item in progress.

## Blocked

No blocked items.

## Done
- [x] **BUG-009 · P1 · Bug:** REST path parameters are percent-decoded. The
  path is split into segments before decoding, so `%2F` stays inside its
  parameter, and an escape that is not UTF-8 is a `BAD_REQUEST`.
  `RpcContext.path` and the new `RpcHttpRequest.decodedPath` are decoded too,
  keeping `/`, `%` and control characters encoded. Breaking: handlers that
  decoded values themselves now decode twice. A non-hex escape such as `%zz`
  stays literal, because Dart's `Uri` rewrites it before the router sees it.

- [x] **HTTP-013 · P1 · Bug:** The REST router picked the first registered
  of several matching routes, so `GET /admin/products/low-stock` reached
  an earlier `/admin/products/:id` and failed with `400`. The most specific
  route now wins: the first literal segment, read left to right, beats a
  parameter. Breaking: registration order no longer matters
  ([#171](https://github.com/ishafiul/dart_orpc/issues/171),
  [#173](https://github.com/ishafiul/dart_orpc/pull/173)).

- [x] **TRANSPORT-007 · P1 · Feature:** `HttpRpcTransport` subscribes to server
  streams: `POST /rpc` or `/rpc/{method}` with `accept: text/event-stream`
  streams the procedure as SSE, and the transport reads it, so one HTTP
  transport serves unary calls and server streams, in browsers too (they
  can't authenticate a WebSocket upgrade, AUTH-003). ShopChat's Flutter web
  client needed it to stream chat with a bearer token.

- [x] **HTTP-008 · P1 · Feature:** `RestMapping.ssePost` maps a server stream
  to a `POST` route that takes its input as a JSON body and streams
  server-sent events. `RestMapping.sse` is `GET` only, so a stream's input
  had to go in the URL, where proxies and access logs keep it. That's wrong
  for chat messages and prompts (ShopChat's `chat.send`), and HTTP clients
  without WebSocket had no way to call such a stream.

- [x] **GEN-008 · P1 · Bug:** The DTO schema registry (and so
  `context.appMetadata.dtoSchemas`) now holds the `@luthor` input and output
  DTOs of every procedure, not only REST-mapped ones. For an RPC-only
  procedure `JsonSchemaGenerator.procedureInput` used to return a bare
  `{"type": "object"}`, so ShopChat's LLM agents got tools without
  parameters and called `cart_add` with no `productId`.

- [x] **GEN-006 · P1 · Bug:** A module's generated root client no longer
  takes the name of a type the module works with. `LlmModule` providing
  `LlmClient` used to generate its own empty `LlmClient` root client, so every
  library importing both (the app's `.orpc.dart`) failed with an ambiguous
  import. Names visible in the module's library (its declarations and
  unprefixed imports) and every provider type in its graph are now reserved,
  and the root client falls back to `LlmClientRoot`.

- [x] **CORE-006 · P1 · DX:** Handlers can read what the app serves with
  `context.appMetadata`: an `RpcAppMetadata` holding the app's
  `ProcedureMetadataRegistry` and `DtoSchemaRegistry`, which the generated
  `buildRpcApp` binds in every call's context next to the invoker (and
  keeps as `app.appMetadata`). `context.invoke` let a handler run a tool an
  LLM chose, but offering the tools needed their metadata and JSON schemas,
  which only the root module's generated functions had, so a feature module
  (ShopChat's chat module, an MCP endpoint) couldn't reach them without
  importing the app it is mounted in. `InMemoryRpcTransport` streams start
  from the app's `callBindings`, so they see it too.

- [x] **GEN-005 · P1 · Bug:** A guard that a global module provides and
  exports can be used with `@UseGuards` in other modules. Generation used to
  fail with "not available as a module provider"; guards are now dependencies
  of their controller, so a feature module takes them as typed requirements
  and the app passes in the global module's instance.
- [x] **CORE-004 · P1 · Bug:** Two sibling modules that use the same DTO (for
  example an `@RpcError` details class listed in both modules' `errors:`) no
  longer make the composed registry fail with `Duplicate DTO schema`. Each
  module emits the DTO's const literal, which Dart canonicalizes, so
  `DtoSchemaRegistry` keeps an identical schema once; a different schema with
  the same name is still rejected.

- [x] **AUTH-002 · P1 · Feature:** `@RequirePermissions(anyOf:, allOf:)` and
  `PermissionGuard<P>` in `dart_orpc_auth`: declarations on controllers and
  procedures all apply, and the guard fails closed (no principal is
  `UNAUTHORIZED`, an unmet requirement `FORBIDDEN`, malformed metadata
  `INTERNAL_ERROR`). `JwtAuthGuard` and `ApiKeyAuthGuard` keep a principal
  that is already bound (`acceptsBoundPrincipal`), so `app.invoke(bindings:)`
  and endpoints that authenticate their own way, such as an MCP route, can
  call guarded procedures as a known caller; before, they demanded a
  credential even though the invoke guide said a bound caller works.
  `basic_app`'s permission guard is now a `PermissionGuard<AuthUser>`.
  The matching rule is the app's: `hasPermission` (wildcards, implied
  permissions) and `allows` (a whole declaration) can be overridden, and
  `PermissionGuard` is built on `MetadataPolicyGuard<P, R>`, which apps
  extend for their own declarative policies with the same fail-closed
  handling.

- [x] **CLIENTGEN-002 · P1 · Architecture:** `dart_orpc_generator` writes a
  contract package next to the server (basic_app's is `apps/basic_app/contract`)
  holding the DTOs, the typed client and its transports. Client apps depend on
  it instead of the server; `apps/client_app` uses only `basic_app_contract`.
- [x] **PKG-001 · P1 · Architecture:** `dart_orpc_contract` is the client-only
  facade: annotations, core, Luthor and the client transports, without
  `dart:io` or `dart:ffi`, so DTOs and contract packages compile for Flutter
  web. `dart_orpc` re-exports it.
- [x] **TRANSPORT-005 · P2 · Feature:** `WebSocketRpcTransport` runs in
  browsers: `RpcWebSocketChannel` picks a `dart:io` or a `package:web_socket`
  browser implementation by conditional import. Browsers cannot send
  handshake headers, so passing `headers` there fails with an explanation.
- [x] **OBS-001 · P1 · Feature:** `dart_orpc_logger` adds structured request
  logging and telemetry: it reads W3C `traceparent` (`RpcTraceContext`),
  starts child spans, and exports through a console exporter or OTLP over
  HTTP (`OtlpHttpExporter`) on a background worker.

- [x] **TRANSPORT-006 · P2 · Feature:** Client-streaming and bidirectional
  RPC over WebSocket. An `@RpcInput() Stream<T>` parameter makes a procedure
  a client stream (returning `Future<O>`) or bidirectional (returning
  `Stream<O>`); core runs it with `RpcClientStreamProcedure` /
  `RpcBidiStreamProcedure`, decoding and validating each input after the
  guards pass. The `dart-orpc.v1` protocol gains `send`, `end` and credit
  `pull` frames, so the server grants `inputWindow` inputs as the handler
  reads them and a slow handler pauses the client's stream. Generated clients
  take a `Stream<T>` through `RpcInputStreamCaller` and
  `RpcInputStreamTransport`, which `WebSocketRpcTransport` and
  `InMemoryRpcTransport` implement. The generator rejects REST mappings,
  resumability, extra parameters, non-DTO and file inputs; OpenAPI leaves
  these procedures out.

- [x] **TRANSPORT-001 · P1 · Feature:** File uploads. `RpcFile` is a DTO
  field type (with `@FileLimits` for size and media types) carried as
  `multipart/form-data`: a `json` part plus one part per file, named by its
  JSON Pointer. `RpcMultipart` in core encodes and decodes it, so the client
  and server share one codec; `HttpRpcTransport` switches to it when an input
  holds files, and `POST /rpc`, `/rpc/{method}` and REST routes accept it.
  Upload DTOs are validated from schema metadata, OpenAPI documents the parts
  and their encodings, and the generator rejects files outside the body and
  in outputs.
- [x] **TRANSPORT-004 · P2 · Feature:** Opt-in WebSocket reconnection
  (`WebSocketReconnectPolicy`, backoff from `RetryPolicy`, observable
  `stateChanges`) and resumable server streams. `@ResumableStream(cursor:)`
  names a checked event field; the server tags events with it (WebSocket
  `next.cursor`, SSE `id:`), and a reconnecting client's last cursor
  (`resumeAfter`, `Last-Event-ID`) reaches the procedure as
  `context.resumeCursor`. Sent unary calls fail on loss; streams resume,
  resubscribe when nothing was delivered, or fail when they cannot resume
  without repeats. Also fixes `RpcStreamCaller`: cancelling a quiet stream
  now cancels the transport call at once instead of waiting for the next
  event.
- [x] **GEN-004 · P2 · Feature:** Freezed union DTOs and generic DTO
  instances, such as `CursorPage<TodoDto>`, as procedure inputs (unions
  only), outputs and stream events. Each variant and instance gets its own
  schema; unions are an OpenAPI `oneOf` with a `discriminator`. Validation
  comes from the same metadata through `LuthorDtoValidators`, since
  luthor_generator cannot generate either, and the generated client decodes
  instances with each type argument's `fromJson`. `CursorPage<T>` and
  `CursorPage.fromOverfetch` are the pagination helpers.
- [x] **AUTH-001 · P1 · Feature:** New `dart_orpc_auth` package, exported
  by the facade: `JwtVerifier` (HMAC, RSA and ECDSA, each key bound to one
  algorithm; `exp`, `nbf`, `iss` and `aud` with leeway; key rotation by
  `kid` from `JwtKeySet` or a cached `RemoteJwks`), and `JwtAuthGuard<P>`
  and `ApiKeyAuthGuard<P>` that bind a typed principal. `@ApiKeyAuth`
  documents API keys as an OpenAPI `apiKey` scheme. `basic_app`'s JWT guard
  now extends `JwtAuthGuard`.
- [x] **ERR-003 · P1 · Feature:** `RpcErrorCode` is a class: apps declare
  codes such as `const RpcErrorCode('CART_LOCKED', 423)`, sent through the
  same `RpcException` and envelope on every transport. Clients decode an
  unknown upper snake case code as an application code with the HTTP status
  instead of rejecting it. `RpcErrorCode.values` became `builtIn`.
- [x] **ERR-005 · P2 · Feature:** `@RpcError` DTOs are typed error details:
  the generated mixin implements `RpcErrorDetails` for
  `RpcException.withDetails`, and a generated `RpcException` getter decodes
  them on clients. `RpcMethod.errors` declares a procedure's codes and
  details, checked for conflicts at build time and recorded as
  `ProcedureErrorMetadata`. OpenAPI documents only those errors and the ones
  the framework can raise for each procedure, with typed details envelopes
  (closes OAPI-002). Deferred from ERR-001
  ([#18](https://github.com/ishafiul/dart_orpc/issues/18)).
- [x] **GEN-003 · P2 · Feature:** REST path, query and header values, both
  `@PathParam`/`@QueryParam` parameters and DTO field bindings, may be enums
  (by their JSON value), `DateTime` (RFC 3339 since HTTP-011) and, for query parameters,
  lists sent as repeated parameters. Generated routes decode them with typed
  `RestValueCodec`s, which replace `decodeRestScalarParameter`, and OpenAPI
  describes them from the new `ProcedureParameterMetadata.valueType` and
  `format`.
- [x] **DI-003 · P1 · Feature:** `RpcInitializable.onInit`, the pair of
  `RpcDisposable`. The generated container awaits it right after building a
  provider and before building anything that depends on it. A failed init or
  async factory disposes everything built so far, in reverse order, and fails
  app creation. `RpcProviderScope` owns what the container built; closing the
  app disposes providers and controllers in reverse build order.
- [x] **DI-002 · P1 · Feature:** `useFactory` bindings may return `Future<T>`
  or `FutureOr<T>`; the container awaits them in dependency order.
  **Breaking:** `buildRpcApp`, `procedureRegistry` and `restRouteRegistry`
  return futures for every app.
- [x] **DI-004 · P1 · Feature:** A generated, typed `<Module>Overrides` class
  with one nullable field per provider, accepted by every app and registry
  builder. An override replaces the provider for every consumer and the app
  neither initializes nor disposes it.
- [x] **HTTP-007 · P1 · Feature:** Mount raw HTTP handlers at a method and
  path (`RpcHttpRoute`) for endpoints outside the contract, such as webhooks
  or an MCP endpoint. They share the REST router (path parameters, 405 with
  `Allow`, duplicate detection), middleware, CORS, metrics and error mapping,
  and stay out of OpenAPI and the client.
- [x] **CORE-003 · P1 · Feature:** `RpcInvoker` calls procedures in-process
  as a remote call runs them (decoding, guards, handler, output validation,
  `mapError`). Every served call binds the app's invoker, so a handler calls
  `context.invoke(method, input)` as its own caller, for example to run an
  LLM tool for the signed-in user; `app.invoke` and `app.invokeStream` call
  from outside a request. Nested calls cannot touch the caller's HTTP
  response, and mapped errors keep the original as `diagnostic`.
- [x] **OAPI-004 · P1 · Feature:** `JsonSchemaGenerator` in
  `dart_orpc_openapi` writes the JSON Schema of a DTO, a type code or a
  procedure's input and output from the build-time DTO metadata, in three
  styles: OpenAPI components, self-contained (`$defs`, recursion-safe) and
  inline (no `$ref`, for LLM tool APIs). `createOpenApiDocument` is built on
  it and now documents nullable fields, list elements and map values, and
  typed `List<T>` and `Map<String, T>` outputs.
- [x] **OAPI-001 · P1 · Feature:** Each unary procedure is reachable at
  `POST /rpc/{method}` (the body is the input, the answer is the RPC
  envelope), and OpenAPI documents procedures without a REST mapping there,
  header-bound fields as header parameters. REST mappings under `/rpc` fail
  generation and app construction; metrics label these calls
  `/rpc/:method`.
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

- [#173](https://github.com/ishafiul/dart_orpc/pull/173): HTTP-013, most
  specific REST route wins.
