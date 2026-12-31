import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_luthor/dart_orpc_luthor.dart';

typedef CreateTodo = ({String title, int priority});

/// With `@luthor` on a DTO, `luthor_generator` writes the schema and
/// `dart_orpc_generator` makes the call to [decodeRpcInputWithLuthor].
final _schema = l.schema({
  'title': l.string().min(3).required(),
  'priority': l.int().min(1).max(5).required(),
});

CreateTodo _decode(Object? input) => decodeRpcInputWithLuthor<CreateTodo>(
  rawInput: input,
  method: 'todo.create',
  validate: (json) => _schema.validateSchema(
    json! as Map<String, Object?>,
    fromJson: (json) =>
        (title: json['title']! as String, priority: json['priority']! as int),
  ),
);

void main() {
  print(_decode({'title': 'Write docs', 'priority': 2}));

  try {
    _decode({'title': 'Go', 'priority': 9});
  } on RpcException catch (error) {
    // The client gets every issue, with its path and code.
    print('${error.code.wireName}: ${error.message}');
  }
}
