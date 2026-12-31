## 0.1.0-dev.26

 - **FIX**: format the packages and put braces around multi-line if bodies.
 - **FIX**: describe every package, link its documentation and add an example.

## 0.1.0-dev.25

 - **FIX**(websocket): log the client and upgrade request of each call.
 - **FIX**: refuse request JSON nested deeper than 512 levels.
 - **FIX**(http): redirect a static directory to its path with a slash.
 - **FIX**(http): report the health timestamp in UTC.
 - **FIX**(http): let health probes pass the rate limiter.
 - **FIX**(http): answer HEAD on health, metrics, docs and OpenAPI.
 - **FIX**(http): answer only CORS preflights in place of the endpoint.
 - **FIX**(http): replace an isolate server worker after an uncaught error instead of stopping all.
 - **FEAT**(auth,core,http): limit procedures by caller over every transport.
 - **FEAT**(http): serve /metrics to Prometheus and protect it with basicAuth.
 - **FEAT**(client): resume server streams over HTTP after a lost connection.

## 0.1.0-dev.24

> Note: This release has breaking changes.

 - **FIX**(http): count requests until their handler ends, and streams apart.
 - **FIX**(websocket): bound what one connection can make the server run and hold.
 - **BREAKING** **FIX**(http): give guards the input of REST and SSE calls.

## 0.1.0-dev.23

 - Update a dependency to the latest release.

## 0.1.0-dev.22

> Note: This release has breaking changes.

 - **REFACTOR**(http): split rpc_http_app.dart and break up its request handling.
 - **REFACTOR**(http): split rpc_http_handler.dart into message, routing and endpoint libraries.
 - **FIX**(rust_http): report a client that leaves a quiet stream.
 - **FIX**(http): accept every method and header for a CORS wildcard.
 - **FIX**(http): send download names outside ASCII.
 - **FIX**(websocket): hold the connection limit and shutdown during an upgrade.
 - **FIX**(http): count the metrics uptime from the start of the app.
 - **FIX**(http): send the right content type for modules, wasm, fonts and more.
 - **FIX**(http): compare the docs credentials in constant time.
 - **FIX**(http): stop blaming the body for every FormatException.
 - **FIX**(http): answer 400 for a malformed escape in an RPC path.
 - **FIX**(http): read a request target that starts with // as a path.
 - **FIX**(http): answer 404 for static paths that name no file.
 - **FIX**(core): report errors of a stream's cleanup instead of leaving them uncaught.
 - **FEAT**(rust_http): stream HTTP/2 request bodies, gzip off-thread and serve WebSockets over HTTP/2.
 - **FEAT**(client,http): batch unary RPC calls (CLIENT-003).
 - **BREAKING** **FIX**(http): hide dotfiles from static file serving.

## 0.1.0-dev.21

> Note: This release has breaking changes.

 - **FIX**(http): Record the body and CSRF rule, and share one media-type parser.
 - **FIX**(dart_orpc): Bind app metadata in InMemoryRpcTransport stream calls.
 - **FEAT**: Stream server-stream procedures over HTTP with HttpRpcTransport (TRANSPORT-007).
 - **FEAT**: Add RestMapping.ssePost for POST server-sent event streams (HTTP-007).
 - **FEAT**(http): Bind the app's metadata in every call's context.
 - **DOCS**: Describe RFC 3339 REST date-time values (HTTP-011).
 - **DOCS**: Describe strict REST value decoding (HTTP-010).
 - **BREAKING** **FIX**(rust_http): require a minimum body rate and cap connections at 10000 by default (SEC-005).
 - **BREAKING** **FIX**(http): Accept multipart bodies only for inputs that hold files (OAPI-009).
 - **BREAKING** **FIX**(http): Refuse cross-site WebSocket upgrades from untrusted origins (SEC-013).
 - **BREAKING** **FIX**(http): Key IPv6 peers by /64 and evict instead of refusing when the rate limit table is full (SEC-009).
 - **BREAKING** **FIX**(http): Answer OPTIONS on REST paths with 204 and list OPTIONS in Allow (HTTP-012).
 - **BREAKING** **FIX**(http): Accept only RFC 3339 date-times with an offset in REST values (HTTP-011).
 - **BREAKING** **FIX**(http): Decode REST int and double values strictly and add lookupRestQueryParameter (HTTP-010).
 - **BREAKING** **FIX**(http): Answer 405s with METHOD_NOT_ALLOWED and unmatched paths with a NOT_FOUND envelope.
 - **BREAKING** **FIX**(http): Enforce request Content-Type and reject cross-site uploads.
 - **BREAKING** **FIX**(generator): Enforce one REST route template grammar.
 - **BREAKING** **FIX**(http): Percent-decode REST path parameters.
 - **BREAKING** **FIX**(http): Match the most specific REST route instead of the first registered.

## 0.1.0-dev.20

> Note: This release has breaking changes.

 - **FEAT**(dart_orpc_core): Add client-stream and bidirectional procedures.
 - **FEAT**(dart_orpc_http): Accept multipart bodies on RPC and REST routes.
 - **FEAT**: Tag resumable stream events with their cursor over WebSocket and SSE.
 - **FEAT**(dart_orpc_http): Mount hand-written RpcHttpRoute handlers alongside the generated REST routes.
 - **FEAT**(dart_orpc_core): Call procedures in-process with RpcInvoker, context.invoke and app.invoke.
 - **FEAT**(dart_orpc_http): Serve each unary procedure at POST /rpc/{method} and document RPC-only procedures in OpenAPI.
 - **BREAKING** **FEAT**(dart_orpc_generator): Decode enum, DateTime and repeated list REST parameters with typed RestValueCodecs.
 - **BREAKING** **FEAT**(dart_orpc_generator): Build apps asynchronously with async provider factories, onInit and typed provider overrides.

## 0.1.0-dev.19

 - Update a dependency to the latest release.

## 0.1.0-dev.18

> Note: This release has breaking changes.

 - **PERF**: Faster dart_orpc on rust_http, and compare dart_orpc against its release (#139).
 - **FIX**(rust_http): Cancel a waiting request when its client disconnects (#141).
 - **FEAT**(rust_http): Serve HTTP/2 with h2 driven by the event loop (#150).
 - **FEAT**(rust_http): Serve HTTPS with rustls (#149).
 - **FEAT**(core): Map domain exceptions to RpcException for every transport (#143).
 - **BREAKING** **FEAT**(core): Let guards and middleware bind typed context values, and make basic_app's permission guard fail closed (#140).

## 0.1.0-dev.17

 - Update a dependency to the latest release.

## 0.1.0-dev.16

 - Update a dependency to the latest release.

## 0.1.0-dev.15

 - Update a dependency to the latest release.

## 0.1.0-dev.14

 - Update a dependency to the latest release.

## 0.1.0-dev.13

> Note: This release has breaking changes.

 - **BREAKING** **FEAT**: Serve on Unix domain sockets (rust_http, dart_orpc_http) (#129).

## 0.1.0-dev.12

> Note: This release has breaking changes.

 - **BREAKING** **FEAT**: Strict lint packages, dart_orpc_logger telemetry, and Delay/RetryPolicy (#125).

## 0.1.0-dev.11

> Note: This release has breaking changes.

 - **BREAKING** **FEAT**(dart_orpc_http): Faster request hot path and byte JSON by default (#121).

## 0.1.0-dev.10

 - **FEAT**(dart_orpc_http): Faster byte JSON bodies, connection options, and accept bursts (#118).

## 0.1.0-dev.9

 - Update a dependency to the latest release.

## 0.1.0-dev.8

> Note: This release has breaking changes.

 - **FIX**(luthor): Hide output validation failures and report diagnostics (#105) (#112).
 - **FEAT**(rust_http): Add a Rust-backed HTTP server with the dart:io API (#114).
 - **FEAT**(http): Attach structured issues to REST decoding failures (#104) (#111).
 - **BREAKING** **FEAT**(dart_orpc_http): Serve every app on rust_http (#115).
 - **BREAKING** **BUILD**(deps): Switch to luthor 1.1 and latest dependencies (#71) (#93).

## 0.1.0-dev.7

> Note: This release has breaking changes.

 - **FEAT**(http): Carry details in the SSE dart-orpc-error event (#30) (#45).
 - **FEAT**(http): Encode HTTP RPC and REST errors with details (#29) (#44).
 - **FEAT**(http): Add transport and call metadata to RpcHttpErrorEvent (#32) (#42).
 - **BREAKING** **FEAT**(http): Report upgrade-handler errors through onError (#33) (#43).

## 0.1.0-dev.6

 - **FEAT**(http): Add isolate server, runtime metrics, CORS policies, and server options.

## 0.1.0-dev.5

 - Update a dependency to the latest release.

## 0.1.0-dev.4

 - **FEAT**: support scalar and void outputs with structured benchmarks (#12).

## 0.1.0-dev.3

 - **FEAT**(http): Add reusable environment reader.
 - **FEAT**(http): Propagate default bindings across request transports.

## 0.1.0-dev.2

 - **REFACTOR**(generator): Improve architecture and regression coverage (#1).
 - **REFACTOR**: replace manual beforeInvoke guards with a declarative guards property in RpcProcedure and RestRoute definitions.
 - **FIX**(http): prevent static path traversal and limit request body size.
 - **FEAT**: HTTP SSE Lifecycle (#8).
 - **FEAT**(static-assets): Implement static asset serving, health checks, and metrics endpoints in RpcHttpApp.
 - **FEAT**: add CORS middleware support and export it for use in HTTP applications.
 - **FEAT**(middleware): RPC app with middleware support.
 - **FEAT**(openapi): Enhance OpenAPI document generation with customizable options and basic auth for documentation access.
 - **FEAT**: Add OpenAPI docs and DTO-based REST input binding.
 - **FEAT**: Add generated REST route support.

