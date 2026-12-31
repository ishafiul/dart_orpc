# rust_http

[Documentation](https://shafi.dev/dart-orpc/packages/rust-http) · [dart_orpc](https://pub.dev/packages/dart_orpc) · [GitHub](https://github.com/ishafiul/dart_orpc)

A native HTTP/1.1 and HTTP/2 server for Dart, with HTTPS. Rust owns the
sockets, TLS and HTTP parsing. Your handlers stay in Dart and use the
`dart:io` `HttpServer` API.

> `dart_orpc_http` serves every dart_orpc app with this server.

## Usage

```dart
import 'dart:io';

import 'package:rust_http/rust_http.dart';

Future<void> main() async {
  final server = await RustHttpServer.bind(3000);
  server.listen((HttpRequest request) {
    request.response.write('Hello World');
    request.response.close();
  });
}
```

Every class implements its `dart:io` interface:

| rust_http | implements |
|---|---|
| `RustHttpServer` | `HttpServer` |
| `RustHttpRequest` | `HttpRequest` |
| `RustHttpResponse` | `HttpResponse` |
| `RustHttpHeaders` | `HttpHeaders` |
| `RustWebSocket` | `WebSocket` |

Pass `shared: true` to `RustHttpServer.bind` on each listener that should
share a port. Pass `streamRequestBodies: true` to receive upload chunks
as they arrive and handle native body read failures in the request stream.

For WebSockets, check `RustWebSocket.isUpgradeRequest(request)` and call
`RustWebSocket.upgrade(request, protocolSelector: ...)`. The same calls
work with `dart:io` requests. Set `socket.pingInterval` to detect peers
that stop responding. During graceful shutdown, the app controls when
to close its upgraded sockets.

## HTTPS

`RustHttpServer.bindSecure` serves TLS 1.2 and 1.3 with
[rustls](https://github.com/rustls/rustls), in the same native loop as the
rest of the connection work. Give it the certificate chain and private key
as PEM:

```dart
final server = await RustHttpServer.bindSecure(
  443,
  tls: await RustHttpTls.fromFiles(
    certificateChain: '/etc/letsencrypt/live/example.com/fullchain.pem',
    privateKey: '/etc/letsencrypt/live/example.com/privkey.pem',
  ),
);
```

- `certificateChain` holds the server's certificate first, then any
  intermediates. `privateKey` is PKCS#8, PKCS#1 (RSA) or SEC1 (EC).
  `RustHttpTls(certificateChain:, privateKey:)` takes the PEM bytes
  directly. `dart:io`'s `SecurityContext` cannot be read back, so it is
  not accepted.
- It takes the same options as `bind`, and requests, responses, streamed
  bodies and WebSocket upgrades (`wss://`) work the same.
- A certificate or key that cannot be used, such as a key that does not
  fit the certificate, throws a `TlsException`.
- A client that does not speak TLS gets no answer.
- Unix domain sockets are plain only.
- A renewed certificate takes effect when the server is bound again.

The crypto backend is `ring`. It has no post-quantum key exchange yet.

## HTTP/2

`bind` and `bindSecure` serve HTTP/2 next to HTTP/1.1; there is nothing to
turn on:

- Over TLS, clients that offer `h2` through ALPN (browsers, curl, HTTP/2
  libraries) get HTTP/2, and the others get HTTP/1.1.
- Over plain TCP, a client that starts with the HTTP/2 preface gets HTTP/2
  ("prior knowledge", h2c), as proxies and load balancers that speak HTTP/2
  to their backends do. HTTP/1.1's `Upgrade: h2c` is not supported.

Handlers see the same `HttpRequest` and `HttpResponse` either way. Each
stream is one request, `:authority` becomes the `Host` header, and
cookies split over several headers are joined. A connection accepts up to
128 concurrent streams. HTTP/2 runs on the [`h2`](https://github.com/hyperium/h2)
crate (the one hyper uses), driven by the same event loop, with no async
runtime.

`streamRequestBodies` and gzip on the helper thread work as over HTTP/1.1.
WebSockets do too: the server announces RFC 8441, so a client that already
has an HTTP/2 connection may open a WebSocket on one of its streams with an
extended `CONNECT`. The handler sees the `GET` upgrade request it knows, and
`RustWebSocket.upgrade` accepts it. There is no `Upgrade`, `Connection` or
`Sec-WebSocket-Key` header on such a request, so check
`RustWebSocket.isUpgradeRequest(request)` instead of the headers.

Try it with `curl --http2-prior-knowledge http://localhost:3000/` or
`curl --http2 https://localhost:3443/`.

## Unix domain sockets

On macOS and Linux, pass a Unix domain socket address instead of a port,
as with `dart:io`:

```dart
final server = await RustHttpServer.bind(
  0,
  address: InternetAddress('/run/app.sock', type: InternetAddressType.unix),
);
```

It behaves like `dart:io`, and the same contract tests run against both:

- The socket file must not exist. A file left by a crashed process makes
  the bind fail, so a process manager should remove it before starting
  the app.
- Closing the server removes the file.
- `server.port` is 0 and `server.address` is the path.
- Peers have no address: `request.connectionInfo.remoteAddress` is
  `InternetAddress('', type: InternetAddressType.unix)`, with port 0.
- With `shared: true` on every bind, servers of one process (e.g. in
  several isolates) accept from the same socket.

Test it with `curl --unix-socket /run/app.sock http://localhost/`. Windows
is not supported; there `bind` throws a `SocketException`.

## Supported platforms

| OS | CPU | Built | Tested in CI |
|---|---|---|---|
| macOS | arm64 (Apple Silicon) | ✅ | ✅ |
| macOS | x64 (Intel) | ✅ | ✅ |
| Linux (glibc) | x64 | ✅ | ✅ |
| Linux (glibc) | arm64 | ✅ | ✅ |
| Windows | x64 | ✅ | ✅ |

CI tests the platforms listed above. Builds from source are available on
Alpine/musl, Windows on ARM, and FreeBSD.

- Linux spreads connections over `SO_REUSEPORT` sockets, one per isolate.
- macOS and Windows share one listening socket between isolates.

## The native library

Apps don't need Rust on the supported platforms above. The build hook
(`hook/build.dart`) takes the first library it finds:

1. `lib_path` from your app's `pubspec.yaml`:
   `hooks: user_defines: rust_http: lib_path: /path/to/librust_http.so`
2. A release build in `native/target/release` (same OS and CPU).
3. A prebuilt library downloaded from the GitHub release
   `rust_http-native-<fingerprint>`. It is checked against the SHA-256 in
   `lib/src/native_build/prebuilt_manifest.dart` and cached, so only the
   first build needs network access. It is skipped if you have changed the
   Rust sources. Set `hooks: user_defines: rust_http: prebuilt: false` to
   turn the download off.
4. A fresh `cargo build --release`, which needs Rust
   (<https://rustup.rs>), for other platforms, offline first builds and
   changed sources.

Use `dart run`, `dart test` or `dart build cli`. `dart build cli` bundles
the library next to the executable, so servers that run the bundle need
neither Rust nor network access. When the library is missing,
`RustHttpServer.bind` throws an `UnsupportedError` that says why.

### `dart compile aot-snapshot` and `dart compile exe`

These commands run no build hooks, so the program does not know where the
library is. On macOS and Linux, `rust_http` then loads it itself, from the
first of these that exists:

1. The path in the `RUST_HTTP_LIB` environment variable.
2. `lib/` or `../lib/` beside the snapshot or executable.
3. `lib/` or `../lib/` beside the running executable (`dartaotruntime`
   for a snapshot).

In `lib/`, the library may be named `librust_http.so` (`.dylib` on macOS)
or carry a target prefix such as `linux-x64-librust_http.so`, as
`dart build cli` bundles it. One way to get the file is from a
`dart build cli` bundle for the same target:

```sh
dart build cli -o build                        # build/bundle/lib/…librust_http.so
dart compile aot-snapshot bin/server.dart -o build/bundle/bin/server.aot
dartaotruntime build/bundle/bin/server.aot     # finds ../lib by itself

RUST_HTTP_LIB=/opt/rust_http/librust_http.so dartaotruntime server.aot
```

The library must match the OS, the CPU and the `rust_http` version: a
library with another ABI version is refused with an error. Windows is not
supported here; use `dart build cli` there.

Linux libraries need glibc 2.17 or newer. Windows libraries link the C
runtime statically.

## HTTP behavior

- `bufferOutput = false` and `flush()` send the response head and body
  promptly for Server-Sent Events.
- `response.deadline` closes the connection when the deadline expires.
- IPv4 clients are reported as standard IPv4 addresses such as `127.0.0.1`.
- When a client closes its connection (or, with HTTP/2, resets its
  stream) while its request waits for an answer, `response.done` fails
  with an `HttpException`, so a handler can stop work no one will read.
  `dart:io` only notices when the answer is written. An answer sent
  afterwards still goes out, to a client that only closed its writing side.
- A handler that pauses a streamed request body or a WebSocket, or does not
  listen yet, slows the client down: once 256 KiB wait in Dart, the server
  stops reading that body or socket until the handler catches up. The body
  timeout does not run meanwhile. While a WebSocket waits like this, a missing
  pong does not close it, and a client that left is noticed once reading goes
  on or a ping cannot be written.
- A streamed body that is still unread when the response is sent is dropped
  once it passes 256 KiB. Reading it after that fails with an `HttpException`.

`test/contract/` runs the same suite against `dart:io` and `RustHttpServer`.

## Security notes

See [SECURITY.md](../../SECURITY.md) to report a vulnerability, and the
[Security guide](../../doc/src/content/docs/guides/security.mdx) for the
threat model (direct exposure or behind a proxy), the known limitations
and the default of every limit and timeout.

- rust_http can serve HTTPS itself (`bindSecure`). On the open internet,
  still consider a reverse proxy or load balancer in front of it to limit
  request rates and absorb abusive clients.
- HTTP/2 uses h2's built-in protection against rapid stream resets and
  header floods, and limits a connection to 128 concurrent streams and
  16 KB of headers. A stream whose body sends nothing for `bodyTimeout`
  gets `408`, as over HTTP/1.1. A connection buffers at most the largest
  allowed body (and at least 16 MiB) across its streams; a stream that
  would pass that is refused with `REFUSED_STREAM`, which clients may
  retry. With `streamRequestBodies` the handler may have the request
  already: then its body stream fails with a `RustHttpBodyException` of
  status `503`.
- `bodyTimeout` restarts with every byte, so on its own a client could
  hold a request open by trickling a byte just before each timeout. Once
  `bodyTimeout` has passed, a body must also average
  `minBodyBytesPerSecond` (240 by default) or it gets `408`.
- At most `maxConnections` connections are open, 10000 by default. Pass
  `null` for no limit.
- Set limits that fit your app: `maxBodySize`, `maxMultipartSize`,
  `bodyTimeout`, `minBodyBytesPerSecond`, `maxConnections` and
  `idleTimeout`.
- `request.uri` is the target as sent: `..` is not removed. Check paths
  before using them for files.
- Framing ambiguities that could smuggle requests get `400`: two different
  `Content-Length` values, `Content-Length` with chunked, and
  `Transfer-Encoding` twice or in HTTP/1.0. Other codings get `501`.
- Requests RFC 9112 rules out never reach Dart. An HTTP/1.1 request
  without exactly one `Host` gets `400` (`dart:io` refuses only a
  duplicate), as does a target that is neither `/path` nor `http(s)://…`.
  `CONNECT`, `OPTIONS *` and methods with a lowercase letter get `501`:
  methods are case-sensitive, so `get` is not `GET`. Over HTTP/2,
  `CONNECT` and lowercase methods get `501` too, except the extended
  `CONNECT` that opens a WebSocket.
- Request heads must end their lines with CRLF; a bare LF gets `400`, as
  in chunk lines, so a proxy in front can't read different headers. The
  trailers of a chunked body follow the rules of a head, and are dropped:
  Dart does not see them.
- `multipart/form-data` gets the `maxMultipartSize` limit only when it is
  the whole media type, over HTTP/1.1 and HTTP/2 alike.
- The default response headers match `dart:io`'s, except
  `x-xss-protection: 0`: `1; mode=block` turns on the XSS auditor of old
  browsers, which leaks information across sites.

## Development

```bash
cd packages/rust_http/native
cargo fmt --check && cargo clippy --all-targets -- -D warnings && cargo test
```

```bash
cd packages/rust_http
dart analyze --fatal-infos && dart test
```

### The record layout

Rust and Dart exchange binary records (`native/src/protocol/` and its
mirror in `lib/src/protocol/`). Golden fixtures in `test/fixtures/protocol/`
keep the two sides in step: Rust writes `inbound.bin` and `constants.txt`,
which the Dart tests decode and compare, and Dart writes `outbound.bin`,
which the Rust tests decode. After an intended layout change, bump
`ABI_VERSION` on both sides and rewrite the fixtures:

```bash
cd packages/rust_http
(cd native && RUST_HTTP_UPDATE_FIXTURES=1 cargo test fixtures)
RUST_HTTP_UPDATE_FIXTURES=1 dart test test/unit/protocol/fixtures_test.dart
```

Keep Rust to framing and limits for request bodies: it hands Dart bytes,
chunks and an end status. Body policy (parsing, multipart, what to do with
the bytes) belongs in Dart, so a change to it does not touch the records.

### Benchmarks

`benchmark/run.sh` measures request bodies (buffered or streamed, several
sizes) and handlers that await, against the release library in
`native/target/release`. It needs [oha](https://github.com/hatoo/oha) and
`jq`:

```bash
cd packages/rust_http
(cd native && cargo build --release)
bash benchmark/run.sh rust          # buffered bodies
bash benchmark/run.sh rust stream   # streamed bodies
bash benchmark/run.sh io            # dart:io, for comparison
```

### Releasing prebuilt libraries

After the Rust sources change, and before publishing the package:

1. On an Apple Silicon Mac, run `bash tool/release_native.sh` in
   `packages/rust_http`. It registers the Mac as a runner for one job, runs
   the `rust_http prebuilt` workflow on `main`, and removes the runner. The
   Mac builds the macOS and Linux libraries and GitHub builds the Windows one.
   The workflow publishes the release `rust_http-native-<fingerprint>`.
2. In the same folder, run `dart run tool/prebuilt.dart update` and
   commit `lib/src/native_build/prebuilt_manifest.dart`.

Without a Mac, run the workflow from the Actions tab with `runner: github`.
GitHub's `macos-latest` runners can queue for a long time. Only a manual run
starts the workflow, so pull requests never reach the Mac.

Fuzzing needs nightly Rust and `cargo install cargo-fuzz`:

```bash
cd packages/rust_http/native
cargo +nightly fuzz run parse_head -- -max_total_time=60
```

The fuzz targets:

- `parse_head` and `chunked_body` cover the request head parser and the
  chunked body decoder.
- `connection` covers the HTTP/1.1 connection state machine over a real
  loopback socket: pipelining, whole and streamed bodies, upgrades, and
  every kind of answer.
- `websocket` covers client frames after an accepted upgrade.
- `h2` covers HTTP/2 frames after the preface, which exercises the glue
  between h2, the loop and Dart.
- `response_records` covers the records Dart sends back, valid or not.

The loop targets share `fuzz/common/mod.rs`. It drives an `EventLoop` the
way Dart does, and its answers are steered by the fuzz input.

`main` runs every target for 60 seconds. The `rust_http fuzz` workflow runs
each one for 20 minutes every night, keeping its corpus between runs, and
uploads the input of any crash.

The library is built with `panic = "abort"`, so a panic ends the process.
Catching panics per connection was considered and rejected for now:

- A panic part way through a turn can leave the loop's shared tables
  (streams, WebSockets, timers, Dart's request accounting) pointing at a
  connection that is gone.
- Carrying on after that would trade a crash for wrong answers.

Fuzzing is the defense instead.

### Dependencies

The `rust_supply_chain` workflow checks the dependencies every day and
whenever a `Cargo.toml` or `Cargo.lock` changes:

- `cargo deny` applies `native/deny.toml` to the library: no known
  advisory, yanked or unmaintained crate, only permissive licenses, and
  crates from crates.io only.
- `cargo audit` checks both lockfiles, the fuzz crate's included, against
  the RustSec database.

Dependabot proposes updates to the Cargo, pub and GitHub Actions
dependencies every week. To run the checks locally:

```bash
cargo install cargo-deny cargo-audit --locked
cd packages/rust_http/native
cargo deny check
cargo audit --deny warnings
```

### Layout

- `native/src/` — `protocol/` (records shared with Dart), `http/` (head
  parsing, body reading, rendering), `connection.rs`, `event_loop.rs` (the
  state and one turn; `event_loop/` has one file per part of the work:
  accept, read, answers, streams, WebSocket, HTTP/2, timers, connections),
  `link.rs` (a connection's socket, plain or TLS), `tls.rs` (the TLS
  configuration), `h2.rs` (HTTP/2 connections), `server.rs` (idle helper
  thread), `websocket.rs`, `compress.rs`, `listener.rs`, `ffi.rs` (the only
  C ABI).
- `lib/src/` — `ffi/` (bindings, loading, and the fallback for programs built without hooks), `engine/` (the `HttpEngine`
  interface and its FFI implementation), `protocol/` (the Dart mirror of the
  records), `http/` (server, request, response, headers, `RustHttpTls`),
  `websocket/`,
  `native_build/` (how the build hook finds the library).
