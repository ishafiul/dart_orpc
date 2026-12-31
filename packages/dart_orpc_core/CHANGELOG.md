## 0.1.0-dev.18

 - **FIX**: format the packages and put braces around multi-line if bodies.
 - **FIX**: describe every package, link its documentation and add an example.

## 0.1.0-dev.17

 - **FIX**: refuse request JSON nested deeper than 512 levels.
 - **FIX**(core,logger): keep and log why an internal error happened.
 - **FEAT**(generator,core): let procedures return a list of DTOs or JSON values.
 - **FEAT**(auth,core,http): limit procedures by caller over every transport.

## 0.1.0-dev.16

> Note: This release has breaking changes.

 - **FIX**(websocket): bound what one connection can make the server run and hold.
 - **BREAKING** **FIX**(http): give guards the input of REST and SSE calls.

## 0.1.0-dev.15

 - **FIX**(core): stop context.invoke letting the client override explicit header-bound input.

## 0.1.0-dev.14

 - **FIX**(generator): support header fields that are not strings over RPC.
 - **FIX**(core): do not let a broken input stream look like a complete one.
 - **FIX**(core): report errors of a stream's cleanup instead of leaving them uncaught.
 - **FEAT**(core): add procedure interceptors.
 - **FEAT**(openapi): add summaries, deprecation, examples and the remaining Luthor rules.
 - **FEAT**(auth): add an optional mode to the JWT and API key guards.

## 0.1.0-dev.13

> Note: This release has breaking changes.

 - **FIX**(core): Keep a DTO schema that sibling modules both contribute once.
 - **FEAT**(core): Carry required, constraints and defaults in parameter and DTO field metadata.
 - **FEAT**: Stream server-stream procedures over HTTP with HttpRpcTransport (TRANSPORT-007).
 - **FEAT**(core): Add RpcAppMetadata and context.appMetadata.
 - **BREAKING** **FIX**(http): Accept multipart bodies only for inputs that hold files (OAPI-009).
 - **BREAKING** **FIX**(openapi): Give each REST route shape one OpenAPI path key (OAPI-008).
 - **BREAKING** **FIX**(generator): Enforce one REST route template grammar.
 - **BREAKING** **FEAT**(core): Add RpcErrorCode.methodNotAllowed (METHOD_NOT_ALLOWED, 405).

## 0.1.0-dev.12

> Note: This release has breaking changes.

 - **FEAT**(dart_orpc_core): Add client-stream and bidirectional procedures.
 - **FEAT**(dart_orpc_core): Add RpcFile, DtoFileType and the RpcMultipart codec.
 - **FEAT**(dart_orpc_core): Add resume cursor metadata and helpers for resumable streams.
 - **FEAT**(dart_orpc_core): Describe union DTOs and generic DTO instances, and add CursorPage.
 - **FEAT**: Add @ApiKeyAuth for generated API key security schemes and client call options.
 - **FEAT**(dart_orpc_openapi): Describe enum, DateTime and list REST parameters from their metadata value type.
 - **FEAT**(dart_orpc_core): Call procedures in-process with RpcInvoker, context.invoke and app.invoke.
 - **BREAKING** **FEAT**(dart_orpc_core): Add application error codes and typed @RpcError details.
 - **BREAKING** **FEAT**(dart_orpc_generator): Build apps asynchronously with async provider factories, onInit and typed provider overrides.

## 0.1.0-dev.11

> Note: This release has breaking changes.

 - **FEAT**(core): Map domain exceptions to RpcException for every transport (#143).
 - **BREAKING** **FEAT**(core): Let guards and middleware bind typed context values, and make basic_app's permission guard fail closed (#140).

## 0.1.0-dev.10

> Note: This release has breaking changes.

 - **BREAKING** **FEAT**: Strict lint packages, dart_orpc_logger telemetry, and Delay/RetryPolicy (#125).

## 0.1.0-dev.9

> Note: This release has breaking changes.

 - **BREAKING** **FEAT**(dart_orpc_http): Faster request hot path and byte JSON by default (#121).

## 0.1.0-dev.8

 - **FEAT**(dart_orpc_http): Faster byte JSON bodies, connection options, and accept bursts (#118).

## 0.1.0-dev.7

> Note: This release has breaking changes.

 - **FIX**(luthor): Hide output validation failures and report diagnostics (#105) (#112).
 - **FEAT**(core): Expose validation issues to clients and OpenAPI, and prove parity (#101) (#113).
 - **FEAT**(core): Add the structured validation issue model (#102) (#109).
 - **FEAT**(generator): Support luthor 1.1 unknown-key modes in DTO metadata and OpenAPI (#90) (#94).
 - **FEAT**(core): Add the DTO schema metadata model (#74) (#85).
 - **BREAKING** **BUILD**(deps): Switch to luthor 1.1 and latest dependencies (#71) (#93).

## 0.1.0-dev.6

 - **FEAT**(core): Add encodeRpcError with safe details fallback (#28) (#41).
 - **FEAT**(core): Add optional details to RpcException and RpcErrorBody (#40).

## 0.1.0-dev.5

 - **FEAT**(core): Add disposable lifecycle, json bytes optimization, and enhanced cancellation.

## 0.1.0-dev.4

 - **FEAT**: Add contract-driven headers and bearer security (#13).

## 0.1.0-dev.3

 - **FEAT**(core): Add typed RPC context bindings.

## 0.1.0-dev.2

 - **REFACTOR**: replace manual beforeInvoke guards with a declarative guards property in RpcProcedure and RestRoute definitions.
 - **FEAT**: Streaming Core (#6).
 - **FEAT**(todos): Add TodoPermissionGuard and RequirePermissions for enhanced access control.
 - **FEAT**(todos): Implement TodoRouteLoggerGuard for logging RPC and REST requests.
 - **FEAT**(todos): Introduce todos database and update todo analysis tags.
 - **FEAT**(core): Expose procedures iterable on registry.
 - **FEAT**: Add OpenAPI docs and DTO-based REST input binding.
 - **FEAT**: Add generated REST route support.

