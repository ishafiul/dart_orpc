#!/usr/bin/env bash
# Runs the HTTP benchmark against the servers built by build.sh.
#
# Workloads:
#   plaintext  GET /plaintext with no headers: the server's own cost.
#   headers    GET /headers with a Chrome request's headers and cookies
#              (tool/browser_headers.txt); the handler reads the user agent,
#              the languages and the session cookie.
#   catalog    GET /catalog?category=books&page=2&limit=10: query coercion
#              and a nested ~2.5 KiB response (dart_orpc servers only).
#   checkout   POST /checkout with ../payloads/checkout.json: a validated
#              nested write (dart_orpc servers only).
#   upload     POST /upload with a 100 KiB body, which the handler reads
#              whole (rust_http servers only).
#   upload_stream  The same on port 18099, where rust_http streams request
#              bodies (rust_http servers only).
#
# Each server answers on port 18098. On Linux the server is
# pinned to SERVER_CPUS CPUs and oha to the others, so the load generator
# never competes with the server. Hyperthreads of one core go to the same
# side. Two CPUs leave a dart:io server's socket thread room to run beside
# the isolate, as it would in production. Every round runs each server once,
# in rotation, so a change in machine load affects them all alike.
#
#   WORKLOADS workloads to run (default: plaintext headers catalog checkout
#             upload upload_stream)
#   SERVERS   servers to run, in order (default: all)
#   SERVER_CPUS  CPUs for the server (default: 2)
#   ROUNDS    rounds (default: 5)
#   DURATION  measured seconds per run (default: 8)
#   WARMUP    warm-up seconds before each run (default: 2)
#   CONNECTIONS  oha connections (default: 64)
set -euo pipefail
cd "$(dirname "$0")"
here=$PWD
build=$here/build
results=${RESULTS:-$here/results}
servers=(${SERVERS:-rust_http rust_http_pub relic hyper deno dart_orpc dart_orpc_pub serverpod shelf})
workloads=(${WORKLOADS:-plaintext headers catalog checkout upload upload_stream})
rounds=${ROUNDS:-5}
duration=${DURATION:-8}
warmup=${WARMUP:-2}
connections=${CONNECTIONS:-64}
base=http://127.0.0.1:18098
url=$base/plaintext
browser=()
while IFS= read -r line; do
  [[ -n $line ]] && browser+=(-H "$line")
done < "$here/tool/browser_headers.txt"

mkdir -p "$results/raw"
# 100 KiB: bigger than a socket read, so the body arrives in parts.
upload_body=$results/upload.bin
head -c 102400 /dev/zero | tr '\0' 'u' > "$upload_body"
server_cpus=${SERVER_CPUS:-2}
server_cpu=() load_cpu=()
cpus="not pinned"
if command -v taskset >/dev/null && (($(nproc) > server_cpus)); then
  # CPUs ordered by core, so the hyperthreads of a core stay together
  mapfile -t order < <(lscpu -p=CPU,CORE | grep -v '^#' | sort -t, -k2,2n -k1,1n | cut -d, -f1)
  on_server=$(IFS=,; echo "${order[*]:0:server_cpus}")
  on_load=$(IFS=,; echo "${order[*]:server_cpus}")
  server_cpu=(taskset -c "$on_server")
  load_cpu=(taskset -c "$on_load")
  cpus="server on CPUs $on_server, oha on CPUs $on_load"
fi
echo "$cpus" > "$results/cpus.txt"
echo "$cpus"

start() {
  case $1 in
    rust_http_pub) exec ${server_cpu[@]+"${server_cpu[@]}"} "$build/dart_pub/bundle/bin/serve" rust_http ;;
    rust_http | relic | shelf) exec ${server_cpu[@]+"${server_cpu[@]}"} "$build/dart/bundle/bin/serve" "$1" ;;
    dart_orpc) exec ${server_cpu[@]+"${server_cpu[@]}"} "$build/dart_orpc/bundle/bin/serve" ;;
    dart_orpc_pub) exec ${server_cpu[@]+"${server_cpu[@]}"} "$build/dart_orpc_pub/bundle/bin/serve" ;;
    hyper) exec ${server_cpu[@]+"${server_cpu[@]}"} "$build/hyper/release/hyper_server" ;;
    deno) exec ${server_cpu[@]+"${server_cpu[@]}"} deno run --allow-net "$here/servers/deno/server.ts" ;;
    serverpod)
      cd "$here/../apps/serverpod_benchmark/serverpod_benchmark_server"
      export SERVERPOD_WEB_SERVER_PORT=18098 SERVERPOD_WEB_SERVER_PUBLIC_PORT=18098
      export SERVERPOD_API_SERVER_PORT=18084 SERVERPOD_API_SERVER_PUBLIC_PORT=18084
      export SERVERPOD_INSIGHTS_SERVER_PORT=18086 SERVERPOD_INSIGHTS_SERVER_PUBLIC_PORT=18086
      for s in API WEB INSIGHTS; do
        export "SERVERPOD_${s}_SERVER_PUBLIC_HOST=127.0.0.1" "SERVERPOD_${s}_SERVER_PUBLIC_SCHEME=http"
      done
      export SERVERPOD_SESSION_CONSOLE_LOG_ENABLED=false SERVERPOD_SESSION_PERSISTENT_LOG_ENABLED=false
      exec ${server_cpu[@]+"${server_cpu[@]}"} "$build/serverpod/bundle/bin/main" --mode production
      ;;
    *) echo "unknown server: $1" >&2 && exit 2 ;;
  esac
}

wait_free() {
  for _ in $(seq 100); do
    curl -s -o /dev/null "$url" || return 0
    sleep 0.1
  done
  echo "port 18098 is still in use" >&2 && exit 1
}

printf 'workload\tserver\tround\trps\tp50_ms\tp99_ms\tbad\n' > "$results/runs.tsv"
for round in $(seq "$rounds"); do
  for server in "${servers[@]}"; do
    wait_free
    (start "$server") > "$results/raw/$server-$round.log" 2>&1 &
    pid=$!
    ok=
    for _ in $(seq 300); do
      if [[ $(curl -s -o /dev/null -w '%{http_code}' "$url") == 200 ]]; then
        ok=1 && break
      fi
      sleep 0.1
    done
    if [[ -z $ok ]]; then
      cat "$results/raw/$server-$round.log" >&2
      echo "$server did not answer GET /plaintext" >&2 && exit 1
    fi
    for workload in "${workloads[@]}"; do
      request=()
      path=/$workload
      origin=$base
      case $workload in
        headers) request=("${browser[@]}") ;;
        catalog | checkout)
          # Application routes: only the dart_orpc servers have them.
          [[ $server == dart_orpc* ]] || continue
          [[ $workload == catalog ]] && path='/catalog?category=books&page=2&limit=10'
          [[ $workload == checkout ]] &&
            request=(-m POST -T application/json -D "$here/../payloads/checkout.json")
          ;;
        upload | upload_stream)
          # Only the rust_http servers have the route and the streaming port.
          [[ $server == rust_http* ]] || continue
          path=/upload
          [[ $workload == upload_stream ]] && origin=http://127.0.0.1:18099
          request=(-m POST -T application/octet-stream -D "$upload_body")
          ;;
      esac
      raw=$results/raw/$workload-$server-$round.json
      ${load_cpu[@]+"${load_cpu[@]}"} oha --no-tui -c "$connections" -z "${warmup}s" \
        ${request[@]+"${request[@]}"} "$origin$path" > /dev/null
      ${load_cpu[@]+"${load_cpu[@]}"} oha --no-tui --output-format json -c "$connections" -z "${duration}s" \
        ${request[@]+"${request[@]}"} "$origin$path" > "$raw"
      python3 -I "$here/tool/row.py" "$raw" "$workload" "$server" "$round" >> "$results/runs.tsv"
      echo "round $round: $(tail -n 1 "$results/runs.tsv")"
    done
    kill -TERM "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
  done
done
python3 -I "$here/tool/summary.py" "$results/runs.tsv" > "$results/summary.md"
cat "$results/summary.md"
