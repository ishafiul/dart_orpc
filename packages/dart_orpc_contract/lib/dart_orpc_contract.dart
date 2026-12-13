/// The browser-safe part of dart_orpc.
///
/// Import this library from DTOs and from generated contract packages. It
/// exports annotations, core types, Luthor validation, and the HTTP and
/// WebSocket client transports. It never imports `dart:io` or `dart:ffi`, so
/// code that uses only this library compiles to JavaScript and runs in Flutter
/// web.
///
/// Server code imports `package:dart_orpc/dart_orpc.dart`, which re-exports
/// this library.
library dart_orpc_contract;

export 'package:dart_orpc_annotations/dart_orpc_annotations.dart';
export 'package:dart_orpc_client/dart_orpc_client.dart';
export 'package:dart_orpc_core/dart_orpc_core.dart';
export 'package:dart_orpc_luthor/dart_orpc_luthor.dart';
