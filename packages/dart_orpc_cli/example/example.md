# Create, serve and watch an app

Install the tool, then create an app:

```sh
dart install dart_orpc_cli
dart_orpc create hello_app
cd hello_app
```

`create` writes an app with one module, gets its dependencies, generates the
code and lints it. Serve it:

```sh
dart_orpc serve
```

While you work on it, let `watch` regenerate the code and restart the server
after each change:

```sh
dart_orpc watch
```

Both take `--project` for an app in another folder:

```sh
dart_orpc watch --project apps/my_app
```

See every option with `dart_orpc <command> --help`.
