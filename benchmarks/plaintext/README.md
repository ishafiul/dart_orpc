# Plaintext benchmark

Every server answers `GET /plaintext` on port 18098:

| Server | What runs |
| --- | --- |
| `rust_http` | A plain `dart:io` handler on `RustHttpServer` |
| `relic` | A Relic 2 router on `relic_native` |
| `hyper` | A hyper `service_fn` on a current-thread tokio runtime |
| `deno` | `Deno.serve` |
| `dart_orpc` | A generated controller route returning a validated `MessageDto` as JSON |
| `serverpod` | A Serverpod web `Route`, from `../apps/serverpod_benchmark`, in production mode |
| `shelf` | A `shelf_router` route on `dart:io` |

The Dart servers run on one isolate and are AOT builds made with
`dart build cli`. `rust_http` and `dart_orpc` are built from this checkout.

## Run it

```sh
benchmarks/plaintext/build.sh
benchmarks/plaintext/run.sh
```

`run.sh` needs `oha`, `deno`, `curl` and `python3`. It runs every server once
per round, in rotation: 2 seconds of warm-up, then 8 measured seconds of
`oha -c 64`. On Linux the server is pinned to 2 CPUs and oha to the others,
with the hyperthreads of a core kept on the same side. Two CPUs give a
`dart:io` server's socket thread room beside the isolate; on one CPU the two
take turns and `dart:io` servers slow down several times. Set `SERVERS`,
`SERVER_CPUS`, `ROUNDS`, `DURATION`, `WARMUP` or `CONNECTIONS` to change the
run.

Results go to `results/`: `runs.tsv` has one row per run, `summary.md` the
mean per server, and `raw/` the oha reports and server logs.

On GitHub, run the **Plaintext benchmark** workflow from the Actions tab. It
writes the summary to the run page, posts it as a comment on the pull request
(a pull request run, or a manual run on a branch with an open pull request),
and uploads `results/` as an artifact.
