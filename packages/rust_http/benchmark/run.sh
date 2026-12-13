#!/usr/bin/env bash
# Benchmarks request bodies and async handlers with oha.
#
#   bash benchmark/run.sh [rust|io] [stream]
#
# Env: DURATION (default 8s), CONNECTIONS (default 64), PORT (default 8099),
# SIZES (body sizes in bytes, default "512 4096 16384 32768 102400"),
# ROUTES (body routes, default "len len-delay"), DELAY (0 skips GET /delay).
# Needs oha and jq. Uses the release library in native/target/release.
set -euo pipefail

cd "$(dirname "$0")/.."
server=${1:-rust}
mode=${2:-buffer}
duration=${DURATION:-8s}
connections=${CONNECTIONS:-64}
port=${PORT:-8099}
sizes=${SIZES:-512 4096 16384 32768 102400}
routes=${ROUTES:-len len-delay}
payloads=$(mktemp -d)
trap 'kill "$pid" 2>/dev/null || true; rm -rf "$payloads"' EXIT

dart run benchmark/body_server.dart "$port" "$server" "$mode" &
pid=$!
for _ in $(seq 1 100); do
  curl -s "http://127.0.0.1:$port/" >/dev/null && break
  sleep 0.2
done

# Prints: label, requests/s, p50 ms, p99 ms.
measure() {
  local label=$1
  shift
  oha -z "$duration" -c "$connections" --no-tui --output-format json "$@" \
    | jq -r --arg label "$label" \
      '"\($label)\t\(.summary.requestsPerSec | floor)\t\(.latencyPercentiles.p50 * 1000 * 100 | floor / 100)\t\(.latencyPercentiles.p99 * 1000 * 100 | floor / 100)"'
}

url="http://127.0.0.1:$port"
# Warm up the JIT.
oha -z 3s -c "$connections" --no-tui -m POST -d '{"a":1}' "$url/len" >/dev/null

printf 'scenario\treq/s\tp50ms\tp99ms\n'
if [ "${DELAY:-1}" != 0 ]; then
  measure 'GET /delay (2ms await)' "$url/delay"
fi
for size in $sizes; do
  head -c "$size" /dev/zero | tr '\0' 'a' >"$payloads/$size"
  for route in $routes; do
    measure "POST /$route ${size}B" -m POST -D "$payloads/$size" "$url/$route"
  done
done
