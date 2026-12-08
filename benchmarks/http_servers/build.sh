#!/usr/bin/env bash
# Builds every benchmark server into build/: Dart servers as AOT bundles
# with `dart build cli`, hyper with cargo. Deno runs from source.
#
# rust_http and dart_orpc are built from this checkout, with rust_http's
# native library compiled from this checkout's Rust code: never a prebuilt
# download, so a pull request measures its own change. rust_http_pub is the
# same server on the newest rust_http release on pub.dev, with that
# release's prebuilt library, for comparison.
#
# build/native.txt says which native library each build bundles.
set -euo pipefail
cd "$(dirname "$0")"
here=$PWD
out=$here/build
rust_http=$here/../../packages/rust_http
rm -rf "$out"
mkdir -p "$out"

case "$(uname -s)" in
  Darwin) library=librust_http.dylib ;;
  *) library=librust_http.so ;;
esac

sha() {
  if command -v sha256sum > /dev/null; then
    sha256sum "$1" | cut -c1-16
  else
    shasum -a 256 "$1" | cut -c1-16
  fi
}

# The checkout's native library. The build hook takes it from
# native/target/release; the servers' pubspecs turn prebuilt downloads off.
(cd "$rust_http/native" && cargo build --release)
local_library=$rust_http/native/target/release/$library

(cd servers/dart && dart pub get && dart build cli -t bin/serve.dart -o "$out/dart")
(cd servers/dart_orpc && dart pub get && dart build cli -t bin/serve.dart -o "$out/dart_orpc")

# Fail rather than measure the wrong library: the build hook's output
# names the library file it chose.
for build in dart dart_orpc; do
  python3 -I - "servers/$build/.dart_tool/hooks_runner/rust_http" "$local_library" <<'PY2'
import glob, json, os, sys
outputs = glob.glob(os.path.join(sys.argv[1], "*", "output.json"))
latest = max(outputs, key=os.path.getmtime) if outputs else None
files = []
if latest:
    files = [a["encoding"]["file"] for a in json.load(open(latest))["assets"]]
if os.path.realpath(sys.argv[2]) not in [os.path.realpath(f) for f in files]:
    sys.exit(f"{sys.argv[1]}: rust_http bundles {files}, not {sys.argv[2]}")
PY2
done

# The same servers on the published rust_http and its prebuilt library.
pub=$out/dart_pub_src
mkdir -p "$pub"
cp -R servers/dart/bin "$pub/"
python3 -I - servers/dart/pubspec.yaml "$pub/pubspec.yaml" <<'PY'
import re, sys
text = open(sys.argv[1]).read()
text = re.sub(r"  rust_http:\n    path: [^\n]+\n", "  rust_http: any\n", text)
text = text[: text.index("\n# Never a prebuilt")] + "\n"
open(sys.argv[2], "w").write(text)
PY
(cd "$pub" && dart pub get && dart build cli -t bin/serve.dart -o "$out/dart_pub")
pub_version=$(sed -n '/^  rust_http:/,/version:/p' "$pub/pubspec.lock" | sed -n 's/^ *version: "\(.*\)"/\1/p')
echo "$pub_version" > "$out/rust_http_pub_version.txt"

# The same dart_orpc app on the newest dart_orpc release: its runtime, its
# generator (the generated code is rebuilt, not copied) and the rust_http
# release it depends on, with that release's prebuilt library.
orpc_pub=$out/dart_orpc_pub_src
mkdir -p "$orpc_pub/lib"
cp -R servers/dart_orpc/bin "$orpc_pub/"
for source in servers/dart_orpc/lib/*.dart; do
  case $source in
    *.g.dart | *.freezed.dart | *.orpc.dart) ;; # generated again below
    *) cp "$source" "$orpc_pub/lib/" ;;
  esac
done
python3 -I - servers/dart_orpc/pubspec.yaml "$orpc_pub/pubspec.yaml" <<'PY'
import re, sys
text = open(sys.argv[1]).read()
# Path dependencies on this checkout become the newest releases.
text = re.sub(r"  (dart_orpc\w*):\n    path: [^\n]+\n", r"  \1: any\n", text)
# The overrides point the whole graph at this checkout: drop them.
text = re.sub(r"dependency_overrides:\n(?:  [^\n]*\n)+\n", "", text)
text = text[: text.index("\n# Never a prebuilt")] + "\n"
open(sys.argv[2], "w").write(text)
PY
(cd "$orpc_pub" &&
  dart pub get &&
  dart run build_runner build --delete-conflicting-outputs &&
  dart build cli -t bin/serve.dart -o "$out/dart_orpc_pub")
orpc_pub_version=$(sed -n '/^  dart_orpc:/,/version:/p' "$orpc_pub/pubspec.lock" | sed -n 's/^ *version: "\(.*\)"/\1/p')
echo "$orpc_pub_version" > "$out/dart_orpc_pub_version.txt"
orpc_pub_rust_http=$(sed -n '/^  rust_http:/,/version:/p' "$orpc_pub/pubspec.lock" | sed -n 's/^ *version: "\(.*\)"/\1/p')

commit=$(git -C "$here" rev-parse --short HEAD 2>/dev/null || echo unknown)
{
  echo "rust_http, dart_orpc: native library built from this checkout ($commit), sha256 $(sha "$local_library")"
  echo "rust_http_pub: rust_http $pub_version from pub.dev, with that release's native library"
  echo "dart_orpc_pub: dart_orpc $orpc_pub_version from pub.dev, on rust_http $orpc_pub_rust_http with that release's native library"
} > "$out/native.txt"
cat "$out/native.txt"

serverpod=$here/../apps/serverpod_benchmark
(cd "$serverpod" && dart pub get)
(cd "$serverpod/serverpod_benchmark_server" &&
  dart run serverpod_cli:serverpod_cli generate &&
  dart build cli -t bin/main.dart -o "$out/serverpod")

(cd servers/hyper && cargo build --release --target-dir "$out/hyper")
