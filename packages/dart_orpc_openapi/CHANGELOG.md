## 0.1.0-dev.19

 - **FIX**: describe every package, link its documentation and add an example.

## 0.1.0-dev.18

 - **FIX**(openapi): list null among the values of a nullable enum.

## 0.1.0-dev.17

 - Update a dependency to the latest release.

## 0.1.0-dev.16

 - Update a dependency to the latest release.

## 0.1.0-dev.15

 - **FIX**(openapi): pin the docs script to a version and an integrity hash.
 - **FEAT**(openapi): add summaries, deprecation, examples and the remaining Luthor rules.
 - **FEAT**(auth): add an optional mode to the JWT and API key guards.

## 0.1.0-dev.14

> Note: This release has breaking changes.

 - **FIX**(openapi): Document DTO parameter defaults, constraints and optionality.
 - **FEAT**(openapi): Document int as integer with format int64 (OAPI-007).
 - **FEAT**(openapi): Document built-in error codes and the NOT_FOUND and METHOD_NOT_ALLOWED answers.
 - **FEAT**(openapi): Add a strict mode that throws for type codes without a schema (OAPI-006).
 - **BREAKING** **FIX**(http): Accept multipart bodies only for inputs that hold files (OAPI-009).
 - **BREAKING** **FIX**(openapi): Give each REST route shape one OpenAPI path key (OAPI-008).
 - **BREAKING** **FIX**(http): Enforce request Content-Type and reject cross-site uploads.
 - **BREAKING** **FIX**(generator): Enforce one REST route template grammar.

## 0.1.0-dev.13

> Note: This release has breaking changes.

 - **FEAT**(dart_orpc_generator): Generate client-stream and bidirectional procedures from Stream inputs.
 - **FEAT**: Validate RpcFile fields and document multipart request bodies in OpenAPI.
 - **FEAT**: Tag resumable stream events with their cursor over WebSocket and SSE.
 - **FEAT**(dart_orpc_openapi): Describe unions as a discriminated oneOf and resolve generic instance type codes.
 - **FEAT**: Add @ApiKeyAuth for generated API key security schemes and client call options.
 - **FEAT**(dart_orpc_openapi): Describe enum, DateTime and list REST parameters from their metadata value type.
 - **FEAT**(dart_orpc_http): Serve each unary procedure at POST /rpc/{method} and document RPC-only procedures in OpenAPI.
 - **FEAT**(dart_orpc_openapi): Generate JSON Schema for DTOs and procedure inputs and outputs.
 - **BREAKING** **FEAT**(dart_orpc_core): Add application error codes and typed @RpcError details.

## 0.1.0-dev.12

 - Update a dependency to the latest release.

## 0.1.0-dev.11

 - Update a dependency to the latest release.

## 0.1.0-dev.10

 - Update a dependency to the latest release.

## 0.1.0-dev.9

 - Update a dependency to the latest release.

## 0.1.0-dev.8

> Note: This release has breaking changes.

 - **FEAT**(core): Expose validation issues to clients and OpenAPI, and prove parity (#101) (#113).
 - **FEAT**(generator): Support luthor 1.1 unknown-key modes in DTO metadata and OpenAPI (#90) (#94).
 - **BREAKING** **FEAT**(openapi): Render OpenAPI schemas from DTO metadata and drop luthor (#77) (#92).
 - **BREAKING** **BUILD**(deps): Switch to luthor 1.1 and latest dependencies (#71) (#93).

## 0.1.0-dev.7

 - **FEAT**(openapi): Document optional error details in RpcErrorBody (#37) (#50).

## 0.1.0-dev.6

 - **FEAT**(ecosystem): Update Luthor validation, OpenAPI docs, and transport tests.

## 0.1.0-dev.5

 - **FEAT**: Add contract-driven headers and bearer security (#13).

## 0.1.0-dev.4

 - **FEAT**: support scalar and void outputs with structured benchmarks (#12).

## 0.1.0-dev.3

 - Update a dependency to the latest release.

## 0.1.0-dev.2

 - **FEAT**: HTTP SSE Lifecycle (#8).
 - **FEAT**(openapi): Enhance OpenAPI document generation with customizable options and basic auth for documentation access.
 - **FEAT**: Add OpenAPI docs and DTO-based REST input binding.

