# dart_orpc_contract

[Documentation](https://shafi.dev/dart-orpc/guides/code-generation) · [dart_orpc](https://pub.dev/packages/dart_orpc) · [GitHub](https://github.com/ishafiul/dart_orpc)

The browser-safe part of `dart_orpc`: annotations, core types, Luthor
validation, and the HTTP and WebSocket client transports. It has no HTTP server
and never imports `dart:io` or `dart:ffi`.

Use it from:

- DTO files that a web or Flutter client also imports
- contract packages that `dart_orpc_generator` writes for a server app

Server apps keep importing `package:dart_orpc/dart_orpc.dart`, which re-exports
this package.

## Integers on the web

On the web, a Dart `int` is a JavaScript number, which holds integers exactly
only up to 2^53 (9007199254740992). A larger value from the server, such as a
64-bit database ID or a timestamp in nanoseconds, arrives rounded, and nothing
reports it. The server and native clients keep the full 64 bits, and OpenAPI
documents `int` as `format: int64`. When a field can exceed 2^53, send it as a
`String` (or a `BigInt` with a custom JSON converter) in DTOs that a web client
uses.
