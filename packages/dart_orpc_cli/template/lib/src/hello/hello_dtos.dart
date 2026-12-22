import 'package:dart_orpc/dart_orpc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'hello_dtos.freezed.dart';
part 'hello_dtos.g.dart';

@Luthor(unknownKeys: .strict)
@freezed
abstract class HelloInput with _$HelloInput {
  const factory HelloInput({@HasMin(2) @HasMax(40) required String name}) =
      _HelloInput;

  factory HelloInput.fromJson(Map<String, dynamic> json) =>
      _$HelloInputFromJson(json);
}

@luthor
@freezed
abstract class Greeting with _$Greeting {
  const factory Greeting({required String message}) = _Greeting;

  factory Greeting.fromJson(Map<String, dynamic> json) =>
      _$GreetingFromJson(json);
}
