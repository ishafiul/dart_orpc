## 0.1.0-dev.24

 - **FIX**: format the packages and put braces around multi-line if bodies.
 - **FIX**: describe every package, link its documentation and add an example.
 - **FEAT**(generator): support build 5.

## 0.1.0-dev.23

 - **FIX**(client): send required header fields in the input over transports without per-call headers.
 - **FIX**(generator): support nullable DTO outputs and reject inputs it cannot carry.
 - **FEAT**(generator,core): let procedures return a list of DTOs or JSON values.
 - **FEAT**(auth,core,http): limit procedures by caller over every transport.
 - **FEAT**(client): resume server streams over HTTP after a lost connection.

## 0.1.0-dev.22

> Note: This release has breaking changes.

 - **BREAKING** **FIX**(http): give guards the input of REST and SSE calls.

## 0.1.0-dev.21

 - Update a dependency to the latest release.

## 0.1.0-dev.20

 - **FEAT**(generator): let the Dart client's output directory be configured.

## 0.1.0-dev.19

 - **FIX**(generator): import other packages' types through their public libraries.
 - **FIX**(generator): escape names and paths in generated strings.
 - **FIX**(generator): keep the timeout and cancellation of request options.
 - **FIX**(generator): support header fields that are not strings over RPC.
 - **FIX**(generator): generate valid clients for void procedures with auth.
 - **FEAT**(generator): document summaries, deprecation and the new string rules in the TypeScript client.
 - **FEAT**(generator): generate a TypeScript client (CLIENTGEN-001).
 - **FEAT**(core): add procedure interceptors.
 - **FEAT**(openapi): add summaries, deprecation, examples and the remaining Luthor rules.
 - **FEAT**(auth): add an optional mode to the JWT and API key guards.

## 0.1.0-dev.18

> Note: This release has breaking changes.

 - **FIX**(generator): Emit DTO field defaults and let defaulted REST fields be absent.
 - **FIX**(dart_orpc_generator): Register the DTO schemas of RPC-only procedures (GEN-008).
 - **FIX**(dart_orpc_generator): Keep the root client name clear of types the module uses (GEN-006).
 - **FIX**(generator): Accept guards that a global module exports.
 - **FEAT**(generator): Forward OpenApiDocumentOptions.strictSchemas to the OpenAPI document.
 - **FEAT**: Add RestMapping.ssePost for POST server-sent event streams (HTTP-007).
 - **FEAT**(generator): Pass the app's procedures and DTO schemas to RpcHttpApp.
 - **BREAKING** **FIX**(openapi): Give each REST route shape one OpenAPI path key (OAPI-008).
 - **BREAKING** **FIX**(generator): Answer a repeated scalar query parameter with BAD_REQUEST (HTTP-010).
 - **BREAKING** **FIX**(generator): Enforce one REST route template grammar.

## 0.1.0-dev.17

> Note: This release has breaking changes.

 - **FEAT**(dart_orpc_generator): Generate client-stream and bidirectional procedures from Stream inputs.
 - **FEAT**: Add @FileLimits and generate procedures that take RpcFile inputs.
 - **FEAT**: Add @ResumableStream with generator checks on the cursor field.
 - **FEAT**(dart_orpc_generator): Generate freezed union DTOs and generic DTO instances.
 - **FEAT**: Add @ApiKeyAuth for generated API key security schemes and client call options.
 - **FEAT**(dart_orpc_http): Mount hand-written RpcHttpRoute handlers alongside the generated REST routes.
 - **FEAT**(dart_orpc_http): Serve each unary procedure at POST /rpc/{method} and document RPC-only procedures in OpenAPI.
 - **BREAKING** **FEAT**(dart_orpc_core): Add application error codes and typed @RpcError details.
 - **BREAKING** **FEAT**(dart_orpc_generator): Decode enum, DateTime and repeated list REST parameters with typed RestValueCodecs.
 - **BREAKING** **FEAT**(dart_orpc_generator): Build apps asynchronously with async provider factories, onInit and typed provider overrides.

## 0.1.0-dev.16

 - **FIX**(dart_orpc_generator): Write contract pubspec constraints the way melos does.
 - **FEAT**(dart_orpc_generator): Generate a browser-safe contract package for client apps.

## 0.1.0-dev.15

 - Update a dependency to the latest release.

## 0.1.0-dev.14

 - Update a dependency to the latest release.

## 0.1.0-dev.13

> Note: This release has breaking changes.

 - **BREAKING** **FEAT**: Strict lint packages, dart_orpc_logger telemetry, and Delay/RetryPolicy (#125).

## 0.1.0-dev.12

 - **REFACTOR**(dart_orpc_generator): Move dependency resolution into an analyzer-free DI layer (#124).
 - **FIX**(dart_orpc_generator): Share a module imported along several paths (#123).

## 0.1.0-dev.11

> Note: This release has breaking changes.

 - **BREAKING** **FEAT**(dart_orpc_http): Faster request hot path and byte JSON by default (#121).

## 0.1.0-dev.10

 - **FIX**(dart_orpc_generator): Share one output encoder across RPC and REST and drop dead registry code (#120).

## 0.1.0-dev.9

 - Update a dependency to the latest release.

## 0.1.0-dev.8

> Note: This release has breaking changes.

 - **FEAT**(http): Attach structured issues to REST decoding failures (#104) (#111).
 - **FEAT**(generator): Support luthor 1.1 unknown-key modes in DTO metadata and OpenAPI (#90) (#94).
 - **FEAT**(generator): Emit DTO schema metadata registries (#76) (#87).
 - **FEAT**(generator): Extract DTO schema metadata at build time (#75) (#86).
 - **BREAKING** **FEAT**(openapi): Render OpenAPI schemas from DTO metadata and drop luthor (#77) (#92).
 - **BREAKING** **BUILD**(deps): Switch to luthor 1.1 and latest dependencies (#71) (#93).

## 0.1.0-dev.7

 - **REFACTOR**(generator): Extract shared graph and contract primitives.

## Unreleased

- Share DTO field discovery between module and field-reference generators;
  reuse parsed REST route patterns for binding, collision checks, and metadata.
- Extract internal graph algorithms; use iterative DFS for module traversal and
  cycle diagnostics, and Kahn ordering for providers while preserving declaration
  order, optional injection, and disposal behavior.

## 0.1.0-dev.6

 - **FEAT**(generator): Support provider bindings and custom REST status and headers.

## 0.1.0-dev.5

 - **FEAT**: Add root-scoped global modules (#14).
 - **FEAT**: Add contract-driven headers and bearer security (#13).

## 0.1.0-dev.4

 - **FEAT**: support scalar and void outputs with structured benchmarks (#12).

## 0.1.0-dev.3

 - **FEAT**(generator): Expose context bindings in generated app builders.

## 0.1.0-dev.2

 - **REFACTOR**(generator): Improve architecture and regression coverage (#1).
 - **REFACTOR**: replace manual beforeInvoke guards with a declarative guards property in RpcProcedure and RestRoute definitions.
 - **REFACTOR**(generator): Split RPC module generator into focused parts.
 - **FEAT**: Streaming Code Generation (#10).
 - **FEAT**(di): share module containers across transports (#4).
 - **FEAT**(generator): Update RPC app generation to include additional options for static assets, health checks, and metrics.
 - **FEAT**(todos): Add TodoPermissionGuard and RequirePermissions for enhanced access control.
 - **FEAT**(todos): Implement TodoRouteLoggerGuard for logging RPC and REST requests.
 - **FEAT**(middleware): RPC app with middleware support.
 - **FEAT**(openapi): Enhance OpenAPI document generation with customizable options and basic auth for documentation access.
 - **FEAT**(generator): Enhance module export functionality and update basic app structure.
 - **FEAT**: Add standalone .orpc generation and todo-based basic app.
 - **FEAT**(generator): Compose imported module outputs.
 - **FEAT**: Add OpenAPI docs and DTO-based REST input binding.
 - **FEAT**: Add generated REST route support.

