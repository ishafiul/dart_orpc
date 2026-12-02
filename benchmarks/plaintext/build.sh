#!/usr/bin/env bash
# Builds every plaintext server into build/: Dart servers as AOT bundles
# with `dart build cli`, hyper with cargo. Deno runs from source.
set -euo pipefail
cd "$(dirname "$0")"
here=$PWD
out=$here/build
rm -rf "$out"
mkdir -p "$out"

(cd servers/dart && dart pub get && dart build cli -t bin/serve.dart -o "$out/dart")
(cd servers/dart_orpc && dart pub get && dart build cli -t bin/serve.dart -o "$out/dart_orpc")

serverpod=$here/../apps/serverpod_benchmark
(cd "$serverpod" && dart pub get)
(cd "$serverpod/serverpod_benchmark_server" &&
  dart run serverpod_cli:serverpod_cli generate &&
  dart build cli -t bin/main.dart -o "$out/serverpod")

(cd servers/hyper && cargo build --release --target-dir "$out/hyper")
