#!/usr/bin/env bash
# Builds every benchmark server into build/: Dart servers as AOT bundles
# with `dart build cli`, hyper with cargo. Deno runs from source.
#
# rust_http and dart_orpc are built from this checkout. rust_http_pub is
# the same server on the newest rust_http on pub.dev, so a change can be
# compared with the release before it is published.
set -euo pipefail
cd "$(dirname "$0")"
here=$PWD
out=$here/build
rm -rf "$out"
mkdir -p "$out"

(cd servers/dart && dart pub get && dart build cli -t bin/serve.dart -o "$out/dart")

# The same servers on the published rust_http.
pub=$out/dart_pub_src
mkdir -p "$pub"
cp -R servers/dart/bin servers/dart/pubspec.yaml "$pub/"
python3 -I - "$pub/pubspec.yaml" <<'PY'
import re, sys
path = sys.argv[1]
text = open(path).read()
text = re.sub(r"  rust_http:\n    path: [^\n]+\n", "  rust_http: any\n", text)
open(path, "w").write(text)
PY
(cd "$pub" && dart pub get && dart build cli -t bin/serve.dart -o "$out/dart_pub")
sed -n '/^  rust_http:/,/version:/p' "$pub/pubspec.lock" | sed -n 's/^ *version: "\(.*\)"/\1/p' > "$out/rust_http_pub_version.txt"

(cd servers/dart_orpc && dart pub get && dart build cli -t bin/serve.dart -o "$out/dart_orpc")

serverpod=$here/../apps/serverpod_benchmark
(cd "$serverpod" && dart pub get)
(cd "$serverpod/serverpod_benchmark_server" &&
  dart run serverpod_cli:serverpod_cli generate &&
  dart build cli -t bin/main.dart -o "$out/serverpod")

(cd servers/hyper && cargo build --release --target-dir "$out/hyper")
