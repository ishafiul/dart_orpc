## 0.1.0-dev.19

 - **FIX**: format the packages and put braces around multi-line if bodies.
 - **FIX**: describe every package, link its documentation and add an example.

## 0.1.0-dev.18

 - **FIX**(client): stop reconnecting to a WebSocket server that accepts and then closes.
 - **FIX**(client): send required header fields in the input over transports without per-call headers.
 - **FEAT**(client): resume server streams over HTTP after a lost connection.
 - **FEAT**(client): add a connect timeout and pings to the WebSocket client.

## 0.1.0-dev.17

 - Update a dependency to the latest release.

## 0.1.0-dev.16

 - Update a dependency to the latest release.

## 0.1.0-dev.15

 - **FIX**(client): cancel a paused stream at once.
 - **FIX**(client): ignore WebSocket frames for calls that have ended.
 - **FEAT**(client,http): batch unary RPC calls (CLIENT-003).
 - **FEAT**(websocket): let clients send their bearer token in a message.

## 0.1.0-dev.14

 - **FEAT**: Stream server-stream procedures over HTTP with HttpRpcTransport (TRANSPORT-007).

## 0.1.0-dev.13

> Note: This release has breaking changes.

 - **FIX**(dart_orpc_client): Cancel the transport call at once when a quiet stream is cancelled.
 - **FEAT**: Stream client inputs over WebSocket with pull-based flow control.
 - **FEAT**(dart_orpc_client): Send inputs that hold files as multipart.
 - **FEAT**(dart_orpc_client): Reconnect WebSocket transports with backoff and resume streams.
 - **FEAT**: Tag resumable stream events with their cursor over WebSocket and SSE.
 - **BREAKING** **FEAT**(dart_orpc_core): Add application error codes and typed @RpcError details.

## 0.1.0-dev.12

 - **FEAT**(dart_orpc_client): Run the WebSocket client transport in browsers.

## 0.1.0-dev.11

 - **FEAT**(client): Add an opt-in retry interceptor for refused calls (#147).
 - **FEAT**(client): Classify client failures with RpcClientException.kind (#145).
 - **FEAT**(client): Add per-call timeouts and cancellation to RpcCallOptions (#144).

## 0.1.0-dev.10

 - Update a dependency to the latest release.

## 0.1.0-dev.9

 - Update a dependency to the latest release.

## 0.1.0-dev.8

 - Update a dependency to the latest release.

## 0.1.0-dev.7

> Note: This release has breaking changes.

 - **FEAT**(core): Expose validation issues to clients and OpenAPI, and prove parity (#101) (#113).
 - **BREAKING** **BUILD**(deps): Switch to luthor 1.1 and latest dependencies (#71) (#93).

## 0.1.0-dev.6

 - **FEAT**(client): Expose error details from HTTP error envelopes (#35) (#48).

## 0.1.0-dev.5

 - **FEAT**(ecosystem): Update Luthor validation, OpenAPI docs, and transport tests.

## 0.1.0-dev.4

 - **FEAT**: Add contract-driven headers and bearer security (#13).

## 0.1.0-dev.3

 - Update a dependency to the latest release.

## 0.1.0-dev.2

 - **FEAT**: Streaming Client Transports (#7).
 - **FEAT**(client): add HTTP RPC interceptors (#3).

