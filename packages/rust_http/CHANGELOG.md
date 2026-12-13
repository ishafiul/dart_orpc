## 0.1.0-dev.11

 - **PERF**(rust_http): Move request bodies of 16 KiB or more to Dart without a copy.
 - **FEAT**(rust_http): Use the prebuilt native libraries from rust_http-native-fed6ba8c8335c698.

## 0.1.0-dev.10

 - **PERF**: Faster dart_orpc on rust_http, and compare dart_orpc against its release (#139).
 - **FIX**(rust_http): Cancel a waiting request when its client disconnects (#141).
 - **FEAT**(rust_http): Use the prebuilt native libraries from rust_http-native-a88cf89b613ce91f.
 - **FEAT**(rust_http): Serve HTTP/2 with h2 driven by the event loop (#150).
 - **FEAT**(rust_http): Serve HTTPS with rustls (#149).
 - **DOCS**(rust_http): Describe HTTPS and HTTP/2 in the README.

## 0.1.0-dev.9

 - **PERF**(rust_http): Faster browser requests: cookies, header name ids, fewer objects (#137).
 - **FEAT**(rust_http): Use the prebuilt native libraries from rust_http-native-e1237aac8bd34022 (#138).

## 0.1.0-dev.8

 - **PERF**(rust_http): Faster request headers, cookies and reads (#134).
 - **FEAT**(rust_http): Use the prebuilt native libraries from rust_http-native-70f928c6c4e1fbc9 (#135).

## 0.1.0-dev.7

 - **FIX**(rust_http): Find a waiting request's slot by its sequence (#132).
 - **FEAT**(rust_http): Use the prebuilt native libraries from rust_http-native-526a35bcdba34f34 (#133).

## 0.1.0-dev.6

 - **FIX**(rust_http): Accept content-length as a list, as shelf_io sets it (#131).

## 0.1.0-dev.5

> Note: This release has breaking changes.

 - **FEAT**(rust_http): Use the prebuilt native libraries from rust_http-native-5bb39373f185b1b1 (#130).
 - **FEAT**(rust_http): Load the native library for programs built without build hooks (#128).
 - **BREAKING** **FEAT**: Serve on Unix domain sockets (rust_http, dart_orpc_http) (#129).

## 0.1.0-dev.4

 - **FEAT**(rust_http): Use the prebuilt native libraries from rust_http-native-89fb6c123572dc7b (#119).
 - **FEAT**(dart_orpc_http): Faster byte JSON bodies, connection options, and accept bursts (#118).

## 0.1.0-dev.3

 - **FEAT**(rust_http): Use the prebuilt native libraries from rust_http-native-ed34a924f031458a (#117).
 - **FEAT**(rust_http): Download prebuilt native libraries so apps build without Rust (#116).

## 0.1.0-dev.2

> Note: This release has breaking changes.

 - **FEAT**(rust_http): Add a Rust-backed HTTP server with the dart:io API (#114).
 - **BREAKING** **FEAT**(dart_orpc_http): Serve every app on rust_http (#115).

