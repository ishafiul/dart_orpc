## 0.1.0-dev.27

 - **FIX**: describe every package, link its documentation and add an example.

## 0.1.0-dev.26

 - **FIX**(websocket): log the client and upgrade request of each call.
 - **FIX**: refuse request JSON nested deeper than 512 levels.
 - **FEAT**(auth,core,http): limit procedures by caller over every transport.

## 0.1.0-dev.25

 - **FIX**(websocket): bound what one connection can make the server run and hold.

## 0.1.0-dev.24

 - Update a dependency to the latest release.

## 0.1.0-dev.23

 - **FIX**(websocket): slow streams down for a client that reads slowly.
 - **FIX**(websocket): hold the connection limit and shutdown during an upgrade.
 - **FIX**(websocket): count cancelled calls until their handler ends.
 - **FIX**(websocket): keep a cancelled call away from the next call with its id.
 - **FIX**(core): report errors of a stream's cleanup instead of leaving them uncaught.
 - **FIX**(websocket): fail only the call whose event cannot be sent.
 - **FIX**(websocket): keep a long client frame type from stopping the server.
 - **FEAT**(websocket): let clients send their bearer token in a message.

## 0.1.0-dev.22

> Note: This release has breaking changes.

 - **FIX**(websocket): Enforce maxFrameBytes in the server before buffering (SEC-008).
 - **BREAKING** **FIX**(http): Refuse cross-site WebSocket upgrades from untrusted origins (SEC-013).

## 0.1.0-dev.21

 - **FEAT**: Stream client inputs over WebSocket with pull-based flow control.
 - **FEAT**: Tag resumable stream events with their cursor over WebSocket and SSE.

## 0.1.0-dev.20

 - **FEAT**(dart_orpc_client): Run the WebSocket client transport in browsers.

## 0.1.0-dev.19

 - Update a dependency to the latest release.

## 0.1.0-dev.18

 - **FEAT**(core): Map domain exceptions to RpcException for every transport (#143).
 - **FEAT**(client): Classify client failures with RpcClientException.kind (#145).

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

 - **FIX**(luthor): Hide output validation failures and report diagnostics (#105) (#112).
 - **FEAT**(rust_http): Add a Rust-backed HTTP server with the dart:io API (#114).
 - **FEAT**(core): Expose validation issues to clients and OpenAPI, and prove parity (#101) (#113).
 - **BREAKING** **FEAT**(dart_orpc_http): Serve every app on rust_http (#115).
 - **BREAKING** **BUILD**(deps): Switch to luthor 1.1 and latest dependencies (#71) (#93).

## 0.1.0-dev.7

> Note: This release has breaking changes.

 - **FEAT**(websocket): Expose error details in the WebSocket client (#36) (#49).
 - **FEAT**(websocket): Carry details in error frames with oversize fallback (#31) (#46).
 - **BREAKING** **FEAT**(http): Report upgrade-handler errors through onError (#33) (#43).

## 0.1.0-dev.6

 - **FEAT**(ecosystem): Update Luthor validation, OpenAPI docs, and transport tests.

## 0.1.0-dev.5

 - Update a dependency to the latest release.

## 0.1.0-dev.4

 - Update a dependency to the latest release.

## 0.1.0-dev.3

 - **FEAT**(http): Propagate default bindings across request transports.

## 0.1.0-dev.2

 - **FEAT**: Websocket Transport (#9).

