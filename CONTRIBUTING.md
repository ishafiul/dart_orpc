# Contributing to dart_orpc

Bug reports, fixes, docs and ideas are all welcome.

- **Found a bug?** [Open an issue](https://github.com/ishafiul/dart_orpc/issues/new) with the package version, what you expected, what happened, and the smallest code that shows it.
- **Planning a feature or a breaking change?** Open an issue first, so we can agree on the design before you build it. Small fixes can go straight to a pull request.
- **Found a security problem?** Please don't open an issue. Follow [SECURITY.md](SECURITY.md).
- **Built something with dart_orpc?** Open an issue or a pull request to add it to the [showcase](https://shafi.dev/dart-orpc/showcase).

## Set up

You need:

- [Dart](https://dart.dev/get-dart) 3.11 or newer
- [Rust](https://rustup.rs) stable. Released versions of `rust_http` download a prebuilt library, but a checkout whose Rust code has changed since the last release builds it from source.

[Fork the repository](https://github.com/ishafiul/dart_orpc/fork), clone your fork, then run this from its root:

```sh
dart pub get
dart run melos run generate
```

Generated code isn't all committed, so run `generate` before you analyze or test, and again after you change a contract or the generator.

To see the framework running, start the example server in [`apps/basic_app`](apps/basic_app). It restarts when you edit:

```sh
dart run melos run dev:basic-app
```

## Make a change

1. Create a branch from `main`.
2. Make the change and add tests for it. Changes to generated output need generator tests too.
3. Update the docs in [`doc/src/content/docs`](doc/src/content/docs) when behavior or public APIs change.
4. Run the checks:

   ```sh
   dart format <files you changed>
   dart run melos run analyze
   dart run melos run test
   ```

   Use `melos run test`, not `melos test`: packages share a native build, so their tests must run one package at a time. While you work, `dart test` inside one package is faster.

5. If you changed Rust code, also run this in `packages/rust_http/native`:

   ```sh
   cargo fmt --check
   cargo clippy --all-targets -- -D warnings
   cargo test
   ```

To preview the docs site, run `npm install` and `npm run dev` in `doc/`.

## Design rules

[AGENTS.md](AGENTS.md) has the full architecture rules. The ones that matter most in review:

- **One source of truth.** RPC, REST, OpenAPI and the clients come from the same metadata. If they disagree, it's a bug.
- **Build time over runtime.** Generate code instead of using reflection or manual registration.
- **Typed public APIs.** Avoid `dynamic`.
- **Clean package boundaries.** The client and contract packages must work in browsers, and `rust_http` knows nothing about dart_orpc.

## Commits and pull requests

Commits follow [Conventional Commits](https://www.conventionalcommits.org), with the package as the scope:

```text
fix(rust_http): report a client that leaves a quiet stream
feat(auth): add an optional mode to the JWT and API key guards
```

Mark a breaking change with `!`, as in `feat(http)!: ...`, and explain it in a `BREAKING CHANGE:` footer. Don't edit any `CHANGELOG.md`: they are generated from the commits at release.

Keep each pull request to one change, and say what it does and how you tested it. CI must pass before it can merge, including at least 90% line coverage for the generator and runtime packages.

## License

By contributing, you agree that your contributions are licensed under the [MIT License](LICENSE).
