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

