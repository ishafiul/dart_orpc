import 'package:dart_orpc_contract/dart_orpc_contract.dart';

/// A DTO that a server and a browser app can both import, because nothing here
/// needs `dart:io`.
final class HelloInput {
  const HelloInput({required this.name});

  factory HelloInput.fromJson(Map<String, Object?> json) =>
      HelloInput(name: json['name']! as String);

  static final schema = l.schema({'name': l.string().min(2).required()});

  static ValidationResult<HelloInput> validate(Object? json) =>
      schema.validateSchema(
        json! as Map<String, Object?>,
        fromJson: HelloInput.fromJson,
      );

  final String name;

  JsonObject toJson() => {'name': name};
}

/// Checks input before it is sent, with the rules the server applies.
void main() {
  for (final name in ['Dart', 'D']) {
    switch (HelloInput.validate(HelloInput(name: name).toJson())) {
      case ValidationSuccess(:final data):
        print('"${data.name}" is valid');
      case ValidationFailure(:final issues):
        print('"$name" is not valid: ${issues.first.message}');
    }
  }
}
