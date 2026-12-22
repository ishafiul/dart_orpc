#!/usr/bin/env bash
# Publishes the prebuilt native libraries, building them on this Mac.
#
#   bash tool/release_native.sh [branch]   # main by default
#
# It registers this Mac as a GitHub Actions runner for one job, starts the
# rust_http prebuilt workflow, waits for it, and removes the runner. The
# repository is public, so the Mac is never left registered. Needs an Apple
# Silicon Mac with Rust and Python 3, and `gh` signed in as an admin.
set -euo pipefail

branch=${1:-main}
workflow=rust_http_prebuilt.yml
label=rust-http-release
repo=$(gh repo view --json nameWithOwner --jq .nameWithOwner)

if [[ $(uname -sm) != 'Darwin arm64' ]]; then
  echo 'This needs an Apple Silicon Mac. Run the workflow with runner: github.' >&2
  exit 1
fi

work=$(mktemp -d)
runner_pid=
cleanup() {
  if [[ -n $runner_pid ]] && kill "$runner_pid" 2>/dev/null; then
    wait "$runner_pid" 2>/dev/null || true
  fi
  # An ephemeral runner removes itself after its job; this covers failures.
  if [[ -f $work/.runner ]]; then
    (cd "$work" && ./config.sh remove --token "$(
      gh api --method POST "repos/$repo/actions/runners/remove-token" --jq .token
    )") || echo "Remove the runner in the repository's Actions settings." >&2
  fi
  rm -rf "$work"
}
trap cleanup EXIT

release=$(gh api repos/actions/runner/releases/latest)
version=$(jq -r '.tag_name | ltrimstr("v")' <<<"$release")
archive="actions-runner-osx-arm64-$version.tar.gz"
digest=$(jq -r --arg name "$archive" \
  '.assets[] | select(.name == $name) | .digest | ltrimstr("sha256:")' <<<"$release")
cd "$work"
curl -fsSLO "https://github.com/actions/runner/releases/download/v$version/$archive"
echo "$digest  $archive" | shasum -a 256 -c -
tar xzf "$archive"

./config.sh --unattended --ephemeral \
  --url "https://github.com/$repo" \
  --token "$(gh api --method POST "repos/$repo/actions/runners/registration-token" --jq .token)" \
  --name "rust-http-release-$$" --labels "$label"
./run.sh &
runner_pid=$!

run_url=$(gh workflow run "$workflow" --repo "$repo" --ref "$branch" -f runner=self-hosted |
  grep -Eo 'https://[^ ]+/actions/runs/[0-9]+')
echo "Building: $run_url"
gh run watch "${run_url##*/}" --repo "$repo" --exit-status --interval 15
