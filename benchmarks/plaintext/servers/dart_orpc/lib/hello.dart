import 'package:dart_orpc/dart_orpc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'hello.freezed.dart';
part 'hello.g.dart';

@luthor
@freezed
abstract class MessageDto with _$MessageDto {
  const factory MessageDto({required String message}) = _MessageDto;

  factory MessageDto.fromJson(Map<String, dynamic> json) =>
      _$MessageDtoFromJson(json);
}

/// `GET /plaintext` as a normal controller route: routing, the request
/// context, middleware, response validation and JSON encoding.
@Controller('hello')
final class HelloController {
  const HelloController();

  @RpcMethod(name: 'plaintext', path: RestMapping.get('/plaintext'))
  MessageDto plaintext(RpcContext _) => _hello;
}

const _hello = MessageDto(message: 'Hello, World!');

@Module(controllers: [HelloController])
final class HelloModule {
  const HelloModule();
}
