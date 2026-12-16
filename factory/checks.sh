#!/usr/bin/env bash
# This project's checks. No model runs here. /factory setup replaces the body
# of run() with this project's commands. During a job, factory/gate.sh runs
# the copy from the default branch, so run it from inside the repository.
set -uo pipefail
cd "$(git rev-parse --show-toplevel 2>/dev/null)" || { echo "CHECKS: RED"; echo "Not inside a git repository"; exit 1; }

log="$(mktemp "${TMPDIR:-/tmp}/checks.XXXXXX")" || { echo "CHECKS: RED"; echo "Cannot create a log file"; exit 1; }

run() {
  # In a Flutter install, `dart` on PATH is a wrapper that writes to the SDK
  # cache; use the SDK's own binary.
  local dart_bin sdk before
  dart_bin="$(asdf which dart 2>/dev/null || command -v dart)" || return 1
  sdk="$(dirname "$dart_bin")/cache/dart-sdk/bin"
  if [ -x "$sdk/dart" ]; then export PATH="$sdk:$PATH"; fi

  dart pub get || return 1
  before="$(git status --porcelain; git diff HEAD)"
  dart run melos run generate || return 1
  if [ "$before" != "$(git status --porcelain; git diff HEAD)" ]; then
    git status --porcelain
    echo "Generated code was out of date. Commit what 'melos run generate' wrote."
    return 1
  fi
  dart run melos run analyze &&
    dart run melos run test:uncovered &&
    dart run melos run test:generator:coverage &&
    dart run melos run test:runtime:coverage &&
    (cd packages/rust_http/native &&
      cargo fmt --check &&
      cargo clippy --all-targets -- -D warnings &&
      cargo test --release)
}

if run >"$log" 2>&1; then
  echo "CHECKS: GREEN"
  rm -f "$log"
else
  echo "CHECKS: RED"
  tail -n 60 "$log"
  echo "Full log: $log"
  exit 1
fi
