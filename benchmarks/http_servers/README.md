# HTTP server benchmark

Every server answers on port 18098, on one isolate or thread:

| Server | What runs |
| --- | --- |
| `rust_http` | A plain `dart:io` handler on `RustHttpServer`, built from this checkout |
| `rust_http_pub` | The same handler on the newest `rust_http` release on pub.dev |
| `relic` | A Relic 2 router on `relic_native` |
| `hyper` | A hyper `service_fn` on a current-thread tokio runtime |
| `deno` | `Deno.serve` |
| `dart_orpc` | Generated controller routes returning a validated `MessageDto` as JSON, built from this checkout |
| `serverpod` | Serverpod web `Route`s, from `../apps/serverpod_benchmark`, in production mode |
| `shelf` | A `shelf_router` router on `dart:io` |

Two workloads:

- **plaintext**: `GET /plaintext` with no headers, answered with
  `Hello, World!`. It measures the server's own cost.
- **headers**: `GET /headers` with the headers and cookies of a Chrome
  request ([tool/browser_headers.txt](tool/browser_headers.txt), about
  1 KB). The handler reads the user agent, the languages and the session
  cookie, as a page handler does, and answers their sizes as text.

`rust_http` against `rust_http_pub` shows what a change does before it is
released. `build.sh` compiles rust_http's native library from this checkout
and the servers' pubspecs turn prebuilt downloads off, so `rust_http` and
`dart_orpc` run this checkout's Rust code; the build fails if the build hook
picked another library. `rust_http_pub` runs the release's own prebuilt
library. `build/native.txt` records both. The Dart servers are AOT builds
made with `dart build cli`.

## Run it

```sh
benchmarks/http_servers/build.sh
benchmarks/http_servers/run.sh
```

`run.sh` needs `oha`, `deno`, `curl` and `python3`. It runs every server once
per round, in rotation; each start runs every workload: 2 seconds of
warm-up, then 8 measured seconds of `oha -c 64`. On Linux the server is
pinned to 2 CPUs and oha to the others, with the hyperthreads of a core kept
on the same side. Two CPUs give a `dart:io` server's socket thread room
beside the isolate; on one CPU the two take turns and `dart:io` servers slow
down several times. Set `SERVERS`, `WORKLOADS`, `SERVER_CPUS`, `ROUNDS`,
`DURATION`, `WARMUP` or `CONNECTIONS` to change the run.

Results go to `results/`: `runs.tsv` has one row per run, `summary.md` the
mean per server and workload, and `raw/` the oha reports and server logs.

On GitHub, run the **HTTP benchmark** workflow from the Actions tab. A pull
request that changes `rust_http`, the dart_orpc runtime or the benchmark
runs it too. It writes the summary to the run page, posts it as a comment on
the pull request (a pull request run, or a manual run on a branch with an
open pull request), and uploads `results/` as an artifact.
