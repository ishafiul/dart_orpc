## 0.1.0-dev.28

 - **FIX**: describe every package, link its documentation and add an example.

## 0.1.0-dev.27

 - **FIX**: keep the fallback of EnvReader.duration as it is.

## 0.1.0-dev.26

 - Update a dependency to the latest release.

## 0.1.0-dev.25

 - Update a dependency to the latest release.

## 0.1.0-dev.24

 - **DOCS**(dart_orpc): describe the package on pub.dev and mark the TypeScript client as released.
 - **DOCS**(dart_orpc): rewrite the package README with setup, clients and benchmarks.

## 0.1.0-dev.23

 - **FIX**(rust_http): report a client that leaves a quiet stream.
 - **FEAT**(client,http): batch unary RPC calls (CLIENT-003).
 - **FEAT**(core): add optional string and boolean EnvReader helpers.

## 0.1.0-dev.22

 - **FIX**(dart_orpc): Bind app metadata in InMemoryRpcTransport stream calls.
 - **FEAT**: Stream server-stream procedures over HTTP with HttpRpcTransport (TRANSPORT-007).

## 0.1.0-dev.21

> Note: This release has breaking changes.

 - **FEAT**: Stream client inputs over WebSocket with pull-based flow control.
 - **FEAT**(dart_orpc_auth): Add JWT and API key guards with JWKS key resolution.
 - **FEAT**(dart_orpc_core): Call procedures in-process with RpcInvoker, context.invoke and app.invoke.
 - **BREAKING** **FEAT**(dart_orpc_core): Add application error codes and typed @RpcError details.
 - **BREAKING** **FEAT**(dart_orpc_generator): Decode enum, DateTime and repeated list REST parameters with typed RestValueCodecs.
 - **BREAKING** **FEAT**(dart_orpc_generator): Build apps asynchronously with async provider factories, onInit and typed provider overrides.

## 0.1.0-dev.20

 - **FEAT**(dart_orpc_contract): Add a browser-safe facade for DTOs and clients.

## 0.1.0-dev.19

 - Update a dependency to the latest release.

## 0.1.0-dev.18

 - **FEAT**(dart_orpc): Add an in-memory client transport for application tests (#148).

## 0.1.0-dev.17

 - Update a dependency to the latest release.

## 0.1.0-dev.16

 - Update a dependency to the latest release.

## 0.1.0-dev.15

 - Update a dependency to the latest release.

## 0.1.0-dev.14

 - Update a dependency to the latest release.

## 0.1.0-dev.13

 - Update a dependency to the latest release.

## 0.1.0-dev.12

> Note: This release has breaking changes.

 - **BREAKING** **FEAT**: Strict lint packages, dart_orpc_logger telemetry, and Delay/RetryPolicy (#125).

## 0.1.0-dev.11

 - Update a dependency to the latest release.

## 0.1.0-dev.10

 - Update a dependency to the latest release.

## 0.1.0-dev.9

 - Update a dependency to the latest release.

## 0.1.0-dev.8

> Note: This release has breaking changes.

 - **BREAKING** **FEAT**(openapi): Render OpenAPI schemas from DTO metadata and drop luthor (#77) (#92).
 - **BREAKING** **BUILD**(deps): Switch to luthor 1.1 and latest dependencies (#71) (#93).

## 0.1.0-dev.7

 - Update a dependency to the latest release.

## 0.1.0-dev.6

 - Update a dependency to the latest release.

## 0.1.0-dev.5

 - Update a dependency to the latest release.

## 0.1.0-dev.4

 - Update a dependency to the latest release.

## 0.1.0-dev.3

 - Update a dependency to the latest release.

## 0.1.0-dev.2

 - **FEAT**: Websocket Transport (#9).
 - **FEAT**: Streaming Core (#6).
 - **FEAT**(todos): Add TodoPermissionGuard and RequirePermissions for enhanced access control.
 - **FEAT**(todos): Implement TodoRouteLoggerGuard for logging RPC and REST requests.
 - **FEAT**(middleware): RPC app with middleware support.
 - **FEAT**(openapi): Enhance OpenAPI document generation with customizable options and basic auth for documentation access.
 - **FEAT**(annotations): Add Module imports and exports.
 - **FEAT**: Add OpenAPI docs and DTO-based REST input binding.

