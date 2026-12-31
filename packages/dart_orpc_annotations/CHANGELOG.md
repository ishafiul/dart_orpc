## 0.1.0-dev.10

 - **FIX**: format the packages and put braces around multi-line if bodies.
 - **FIX**: describe every package, link its documentation and add an example.

## 0.1.0-dev.9

 - **FEAT**(core): add procedure interceptors.
 - **FEAT**(openapi): add summaries, deprecation, examples and the remaining Luthor rules.
 - **FEAT**(auth): add an optional mode to the JWT and API key guards.

## 0.1.0-dev.8

 - **FEAT**: Add RestMapping.ssePost for POST server-sent event streams (HTTP-007).

## 0.1.0-dev.7

> Note: This release has breaking changes.

 - **FEAT**: Add @FileLimits and generate procedures that take RpcFile inputs.
 - **FEAT**: Add @ResumableStream with generator checks on the cursor field.
 - **FEAT**: Add @ApiKeyAuth for generated API key security schemes and client call options.
 - **BREAKING** **FEAT**(dart_orpc_core): Add application error codes and typed @RpcError details.
 - **BREAKING** **FEAT**(dart_orpc_generator): Build apps asynchronously with async provider factories, onInit and typed provider overrides.

## 0.1.0-dev.6

> Note: This release has breaking changes.

 - **BREAKING** **FEAT**(dart_orpc_lints): Provider roles with @Service/@Repository and layering rules (#127).

## 0.1.0-dev.5

> Note: This release has breaking changes.

 - **BREAKING** **BUILD**(deps): Switch to luthor 1.1 and latest dependencies (#71) (#93).

## 0.1.0-dev.4

 - **FEAT**(annotations): Add provider bindings and custom REST status and headers.

## 0.1.0-dev.3

 - **FEAT**: Add root-scoped global modules (#14).
 - **FEAT**: Add contract-driven headers and bearer security (#13).

## 0.1.0-dev.2

 - **FEAT**: HTTP SSE Lifecycle (#8).
 - **FEAT**(todos): Add TodoPermissionGuard and RequirePermissions for enhanced access control.
 - **FEAT**(todos): Implement TodoRouteLoggerGuard for logging RPC and REST requests.
 - **FEAT**(annotations): Add Module imports and exports.
 - **FEAT**: Add OpenAPI docs and DTO-based REST input binding.
 - **FEAT**: Add generated REST route support.

