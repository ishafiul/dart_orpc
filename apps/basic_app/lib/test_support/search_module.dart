import 'package:dart_orpc/dart_orpc.dart';
import 'package:json_annotation/json_annotation.dart';

part 'search_module.g.dart';

@JsonEnum(fieldRename: FieldRename.snake)
enum SearchStatus { open, onHold }

@luthor
@JsonSerializable()
final class SearchFilterDto {
  const SearchFilterDto({
    required this.createdBefore,
    required this.tags,
    this.status,
  });

  factory SearchFilterDto.fromJson(Map<String, Object?> json) =>
      _$SearchFilterDtoFromJson(json);

  final DateTime createdBefore;
  final List<String> tags;
  final SearchStatus? status;

  Map<String, Object?> toJson() => _$SearchFilterDtoToJson(this);
}

@luthor
@JsonSerializable()
final class SearchEchoDto {
  const SearchEchoDto({
    required this.ids,
    required this.tags,
    this.status,
    this.since,
  });

  factory SearchEchoDto.fromJson(Map<String, Object?> json) =>
      _$SearchEchoDtoFromJson(json);

  final List<int> ids;
  final List<String> tags;
  final SearchStatus? status;
  final DateTime? since;

  Map<String, Object?> toJson() => _$SearchEchoDtoToJson(this);
}

@Controller('search')
final class SearchController {
  @RpcMethod(name: 'byParameters', path: RestMapping.get('/search'))
  SearchEchoDto byParameters(
    @QueryParam() SearchStatus status,
    @QueryParam() DateTime? since,
    @QueryParam('id') List<int> ids,
    @QueryParam('tag') List<String>? tags,
  ) => SearchEchoDto(
    ids: ids,
    tags: tags ?? const [],
    status: status,
    since: since,
  );

  @RpcMethod(name: 'byFilter', path: RestMapping.get('/search/filter'))
  SearchEchoDto byFilter(@RpcInput() SearchFilterDto input) => SearchEchoDto(
    ids: const [],
    tags: input.tags,
    status: input.status,
    since: input.createdBefore,
  );
}

@Module(controllers: [SearchController])
final class SearchModule {
  const SearchModule();
}
