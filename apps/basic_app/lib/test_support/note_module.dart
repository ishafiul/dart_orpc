import 'package:dart_orpc/dart_orpc.dart';
import 'package:json_annotation/json_annotation.dart';

part 'note_module.g.dart';

const noteUserHeader = 'x-user';
const noteUnknownOwner = 'nobody';
const _notOwnerMessage = 'This note is not yours.';

@luthor
@JsonSerializable()
final class NoteOwnerDto {
  const NoteOwnerDto({required this.owner});

  factory NoteOwnerDto.fromJson(Map<String, Object?> json) =>
      _$NoteOwnerDtoFromJson(json);

  final String owner;

  Map<String, Object?> toJson() => _$NoteOwnerDtoToJson(this);
}

final class NoteOwnerGuard implements RpcGuard {
  @override
  void canActivate(RpcGuardContext context) {
    final input = context.input;
    if (input is NoteOwnerDto &&
        input.owner != context.rpcContext.headerValue(noteUserHeader)) {
      throw RpcException.forbidden(_notOwnerMessage);
    }
  }
}

@UseGuards([NoteOwnerGuard])
@Controller('note')
final class NoteController {
  @RpcMethod(name: 'read', path: RestMapping.get('/notes/:owner'))
  String read(
    @RpcInput(
      binding: RpcInputBinding(path: [RpcInputField<NoteOwnerDto>('owner')]),
    )
    NoteOwnerDto input,
  ) => _noteOf(input);

  @RpcMethod(name: 'replace', path: RestMapping.post('/notes'))
  String replace(@RpcInput() NoteOwnerDto input) => _noteOf(input);

  @RpcMethod(name: 'owner', path: RestMapping.post('/notes/owner'))
  NoteOwnerDto? owner(@RpcInput() NoteOwnerDto input) =>
      input.owner == noteUnknownOwner ? null : input;

  @RpcMethod(name: 'watch', path: RestMapping.sse('/notes/:owner/events'))
  Stream<String> watch(
    @RpcInput(
      binding: RpcInputBinding(path: [RpcInputField<NoteOwnerDto>('owner')]),
    )
    NoteOwnerDto input,
  ) => Stream.value(_noteOf(input));

  String _noteOf(NoteOwnerDto input) => 'note of ${input.owner}';
}

@Module(controllers: [NoteController], providers: [NoteOwnerGuard])
final class NoteModule {
  const NoteModule();
}
