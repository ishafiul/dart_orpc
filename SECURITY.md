# Security policy

## Supported versions

dart_orpc and rust_http are pre-1.0 (`0.1.0-dev`). Only the latest
published version of each package gets security fixes. A fix ships as a new
dev release; nothing is backported.

| Package                     | Supported      |
| --------------------------- | -------------- |
| Latest `0.1.0-dev.*`        | Yes            |
| Older versions              | No             |

## Reporting a vulnerability

Please do not open a public issue for a security problem.

Report it privately through GitHub instead: open the repository's
**Security** tab and choose **Report a vulnerability**. Include:

- the affected package and version
- what an attacker can do, and what they need (network access only, a
  logged-in client, a malicious dependency)
- a reproduction: a request, a test or a short program
- for rust_http, whether it is served directly or behind a proxy, and over
  HTTP/1.1, HTTP/2 or WebSocket

You should get an answer within 7 days. Once the problem is confirmed, it is
fixed in a new release, then disclosed in a GitHub security advisory that
credits you, unless you ask not to be credited.

## Scope

In scope:

- `rust_http`, the native HTTP server. That includes its Rust code (request
  parsing, HTTP/2, TLS, WebSocket) and its Dart API.
- The dart_orpc runtime packages: HTTP and WebSocket transports, validation,
  CORS and CSRF checks, rate limiting, error envelopes.
- Code that `dart_orpc_generator` writes, when the generated code is unsafe
  even though the contract it was generated from is correct.

Out of scope:

- Problems in your own application code: handlers, guards, how you store
  secrets.
- Denial of service through traffic volume alone, such as a flood that would
  overwhelm any server of the same size. Resource exhaustion through a small
  number of requests is in scope: a few slow connections that hold a lot of
  memory, for example.
- Deployments that ignore the [threat model](doc/src/content/docs/guides/security.mdx):
  for example, an internet-facing rust_http without limits on connections
  or body time.

## Threat model and defaults

The [Security guide](doc/src/content/docs/guides/security.mdx) explains
what rust_http defends against, when to put a reverse proxy in front of it,
and the default for every limit and timeout.
