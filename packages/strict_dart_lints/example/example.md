# Turn on the strict rules

Add the package:

```sh
dart pub add dev:strict_dart_lints
```

Include a preset and turn on the plugin in the `analysis_options.yaml` at the
root of the package or workspace:

```yaml
include: package:strict_dart_lints/strict.yaml

plugins:
  strict_dart_lints: ^0.1.0-dev.2
```

`dart analyze` now reports code that hides a problem:

```dart
int lengthOf(String? name) => name!.length; // no_null_assertion
```

Handle the missing value instead:

```dart
int lengthOf(String? name) => name?.length ?? 0;
```

For a published package, include `package:strict_dart_lints/library.yaml`,
which also asks for documentation on the public API.
