#!/usr/bin/env bash
# Builds the native library for each named platform into <out>, as
# <platform>-<library file>. The rust_http prebuilt workflow runs it.
#
#   bash tool/build_prebuilt.sh <out> macos-arm64 macos-x64 linux-x64 ...
#
# macOS libraries need a Mac and the Windows one needs Windows. The Linux
# ones build on macOS or Linux, through cargo-zigbuild, against glibc 2.17 so
# they load on old distributions.
set -euo pipefail

out=$1
shift
mkdir -p "$out"
out=$(cd "$out" && pwd)
cd "$(dirname "$0")/../native"

# Panic messages hold source paths, and the libraries are public.
hide_home="--remap-path-prefix=$HOME=/build"

build() { # <platform> <rust target> <library file> <cargo arguments...>
  local platform=$1 target=$2 file=$3
  shift 3
  echo "== $platform"
  rustup target add "$target"
  RUSTFLAGS="${RUSTFLAGS:-} $hide_home" cargo "$@"
  if grep -aqF "$HOME/" "target/$target/release/$file"; then
    echo "$platform: the library contains paths under $HOME" >&2
    exit 1
  fi
  cp "target/$target/release/$file" "$out/$platform-$file"
}

build_macos() { # <platform> <rust target> <oldest macOS>
  # The install name is the build path by default. Dart's build replaces it
  # with its own, which needs the header padding.
  RUSTFLAGS='-C link-arg=-Wl,-install_name,@rpath/librust_http.dylib -C link-arg=-Wl,-headerpad_max_install_names' \
    MACOSX_DEPLOYMENT_TARGET=$3 \
    build "$1" "$2" librust_http.dylib build --release --locked --target "$2"
}

build_linux() { # <platform> <rust target>
  if ! command -v cargo-zigbuild >/dev/null; then
    local venv
    venv="$(mktemp -d)/zig"
    python3 -m venv "$venv"
    "$venv/bin/pip" install --quiet ziglang cargo-zigbuild
    PATH="$venv/bin:$PATH"
  fi
  build "$1" "$2" librust_http.so zigbuild --release --locked --target "$2.2.17"
}

for platform in "$@"; do
  case $platform in
    macos-arm64) build_macos "$platform" aarch64-apple-darwin 11.0 ;;
    macos-x64) build_macos "$platform" x86_64-apple-darwin 10.15 ;;
    linux-x64) build_linux "$platform" x86_64-unknown-linux-gnu ;;
    linux-arm64) build_linux "$platform" aarch64-unknown-linux-gnu ;;
    windows-x64)
      RUSTFLAGS='-C target-feature=+crt-static' \
        build "$platform" x86_64-pc-windows-msvc rust_http.dll \
        build --release --locked --target x86_64-pc-windows-msvc
      ;;
    *)
      echo "Unknown platform: $platform" >&2
      exit 64
      ;;
  esac
done
