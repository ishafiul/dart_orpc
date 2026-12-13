# dart_orpc_contract

The browser-safe part of `dart_orpc`: annotations, core types, Luthor
validation, and the HTTP and WebSocket client transports. It has no HTTP server
and never imports `dart:io` or `dart:ffi`.

Use it from:

- DTO files that a web or Flutter client also imports
- contract packages that `dart_orpc_generator` writes for a server app

Server apps keep importing `package:dart_orpc/dart_orpc.dart`, which re-exports
this package.
