# Lint a dart_orpc app

Add the package:

```sh
dart pub add dev:dart_orpc_lints
```

Turn on both plugins in the `analysis_options.yaml` at the root of the app:

```yaml
include: package:dart_orpc_lints/app.yaml

plugins:
  strict_dart_lints: ^0.1.0-dev.2
  dart_orpc_lints: ^0.1.0-dev.5
```

`dart analyze` now reports code that breaks the architecture, such as a
controller that uses a repository directly:

```dart
@Repository()
final class TodoRepository {
  const TodoRepository();
}

@Controller('todo')
final class TodoController {
  const TodoController(this.todos);

  final TodoRepository todos; // layer_dependencies
}
```

Inject a `@Service()` that uses the repository instead.
