# Project facts

## Stack
- `dart_orpc`: a contract-first, RPC-first Dart framework. REST, OpenAPI and
  typed clients are generated from the same contract.
- Dart 3.14 pub workspace with Melos scripts (root `pubspec.yaml`).
- `packages/rust_http/native`: the HTTP server's Rust crate, used over FFI.
- CI: `.github/workflows/ci.yml`, `rust_http.yml`, `http_benchmark.yml`.

## Layout
- `packages/*`: the framework. `apps/basic_app`: the acceptance app, with its
  generated contract package in `apps/basic_app/contract`. `apps/client_app`:
  a client of that package. `examples/`: Flutter, outside the workspace.
- `doc/src/content/docs`: the user documentation site.
- `tool/`: coverage scripts. `benchmarks/`: excluded from analysis.

See `factory/architecture.md` for how the parts fit, and `AGENTS.md` for the
product rules.

## Conventions
- Tests first. Name them `group('Given ...')` / `test('When ... then ...')`,
  in the package's `test/` folder.
- `TODO.md` is the tracker: update the item a job works on, and record work it
  discovers. No release or pub.dev tasks.
- Update the docs site when behaviour that users see changes.
- Conventional commits, such as `fix(http): ...`. A breaking change gets `!`
  and a `BREAKING CHANGE:` footer.
- Never edit `CHANGELOG.md`; `melos version` writes it.
- Never edit generated files (`.orpc.dart`, `.g.dart`, `.freezed.dart`) by
  hand.
- `packages/dart_orpc_client` and `dart_orpc_contract` must stay browser-safe.
- The HTTP benchmark runs only on a pull request labelled `benchmark` (or by
  hand); it fails when the change is more than 10% slower than the last
  release, so keep request hot paths cheap. Pull requests run lint and the
  Linux x64 tests of `rust_http`; every target and the fuzzers run on main.

## Commands
- Resolve: `dart pub get`
- Generate: `dart run melos run generate`
- Analyze: `dart run melos run analyze`
- Test one package: `cd packages/<name> && dart test` (run from the package,
  or native libraries are not bundled)
- All tests: `dart run melos run test`
- Coverage gates (90%): `dart run melos run test:generator:coverage` and
  `test:runtime:coverage`
- Rust: in `packages/rust_http/native`, `cargo fmt`,
  `cargo clippy --all-targets -- -D warnings`, `cargo test --release`
- Auto-format: `dart format <files you changed>` and `cargo fmt`. Do not run
  `dart format .`: some files on `main` are not formatted, and it would
  rewrite them.
- Every check: `bash factory/checks.sh`

## Running checks
- TLS and Unix-socket tests, and Dart's telemetry log, fail inside Claude
  Code's sandbox. Run `bash factory/checks.sh` (and only that, or a single
  failing test file to confirm it) outside the sandbox, through the normal
  permission prompt. Never skip a test because of it.
- `dart` on PATH may be a Flutter wrapper that fails in the sandbox; the SDK
  binary is in `<flutter>/bin/cache/dart-sdk/bin`.

## Visual tests
None. `apps/basic_app/test/openapi_golden_test.dart` compares the generated
OpenAPI document with a golden, and `packages/rust_http/test/fixtures/protocol`
holds Rust/Dart protocol fixtures. Regenerate either only for an intended
change.

## Known gate limit
The gate rejects added `// ignore` lines, and generated files contain them.
A job that adds a new committed generated file goes RED; do not hide the line
or hand-edit the file. Stop and say so, so a person can decide.
