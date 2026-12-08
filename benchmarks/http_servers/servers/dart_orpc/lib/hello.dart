import 'package:dart_orpc/dart_orpc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

import 'workloads.dart';

export 'workloads.dart';

part 'hello.freezed.dart';
part 'hello.g.dart';

@luthor
@freezed
abstract class MessageDto with _$MessageDto {
  const factory MessageDto({required String message}) = _MessageDto;

  factory MessageDto.fromJson(Map<String, dynamic> json) =>
      _$MessageDtoFromJson(json);
}

/// The benchmark routes as normal controller routes: routing, the request
/// context, middleware, response validation and JSON encoding.
@Controller('hello')
final class HelloController {
  const HelloController();

  @RpcMethod(name: 'plaintext', path: RestMapping.get('/plaintext'))
  MessageDto plaintext(RpcContext _) => _hello;

  /// What a page handler reads on a browser request: the user agent, the
  /// languages and the session cookie.
  @RpcMethod(name: 'headers', path: RestMapping.get('/headers'))
  MessageDto headers(RpcContext context) {
    final agent = context.headerValue('user-agent') ?? '';
    final languages =
        context.headerValue('accept-language')?.split(',').length ?? 0;
    final session = _cookie(context.headerValue('cookie'), 'session');
    return MessageDto(
      message: '${agent.length} $languages ${session?.length ?? 0}',
    );
  }
}

String? _cookie(String? header, String name) {
  if (header == null) return null;
  for (final pair in header.split(';')) {
    final at = pair.indexOf('=');
    if (at > 0 && pair.substring(0, at).trim() == name) {
      return pair.substring(at + 1).trim();
    }
  }
  return null;
}

const _hello = MessageDto(message: 'Hello, World!');

@Module(
  controllers: [HelloController, WorkloadController],
  providers: [WorkloadService],
)
final class HelloModule {
  const HelloModule();
}
