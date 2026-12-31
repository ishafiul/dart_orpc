# dart_orpc_cli

[Documentation](https://shafi.dev/dart-orpc/packages/cli) · [dart_orpc](https://pub.dev/packages/dart_orpc) · [GitHub](https://github.com/ishafiul/dart_orpc)

Command-line tooling for `dart_orpc` application development, including
serving a generated application and watching source files for regeneration and
restart.

```sh
dart run dart_orpc_cli:dart_orpc --help
```

## Create an app

```sh
dart_orpc create hello_app
cd hello_app
dart run bin/server.dart
```

Then open `http://127.0.0.1:3000`. The app has one module, `hello`, served over
RPC and `GET /hello/:name`, an HTML page that calls it, tests, a CI workflow
and a `.gitignore`.

`create` gets the latest dependencies, generates the code and lints the app
with `dart_orpc_lints`. The lint rules are always on, and the app's CI fails on
any issue. `--no-pub-get` only writes the files.

## Changing the template

The app is in `template/`, under the name `orpc_starter`. The published package
has no such folder, so the files are embedded in
`lib/src/project_template_files.dart`. After a change, run:

```sh
dart run tool/embed_template.dart
dart test
dart test --run-skipped --tags e2e # creates an app, checks it and calls it
```
