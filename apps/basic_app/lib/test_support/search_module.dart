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
    @HasMin(1) @HasMax(50) this.limit = 10,
  });

  factory SearchFilterDto.fromJson(Map<String, Object?> json) =>
      _$SearchFilterDtoFromJson(json);

  final DateTime createdBefore;
  final List<String> tags;
  final SearchStatus? status;
  final int limit;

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
    this.limit,
  });

  factory SearchEchoDto.fromJson(Map<String, Object?> json) =>
      _$SearchEchoDtoFromJson(json);

  final List<int> ids;
  final List<String> tags;
  final SearchStatus? status;
  final DateTime? since;
  @JsonKey(includeIfNull: false)
  final int? limit;

  Map<String, Object?> toJson() => _$SearchEchoDtoToJson(this);
}

@luthor
@JsonSerializable()
final class TenantSearchDto {
  const TenantSearchDto({
    required this.tenant,
    required this.status,
    required this.text,
  });

  factory TenantSearchDto.fromJson(Map<String, Object?> json) =>
      _$TenantSearchDtoFromJson(json);

  @FromHeader('x-tenant')
  final int tenant;
  @FromHeader('x-status')
  final SearchStatus status;
  final String text;

  Map<String, Object?> toJson() => _$TenantSearchDtoToJson(this);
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
    limit: input.limit,
  );

  @RpcMethod(name: 'byTenant', path: RestMapping.post('/search/tenant'))
  SearchEchoDto byTenant(@RpcInput() TenantSearchDto input) => _echo(input);

  @RpcMethod(
    name: 'watchTenant',
    path: RestMapping.ssePost('/search/tenant/events'),
  )
  Stream<SearchEchoDto> watchTenant(@RpcInput() TenantSearchDto input) =>
      Stream.value(_echo(input));

  static SearchEchoDto _echo(TenantSearchDto input) => SearchEchoDto(
    ids: [input.tenant],
    tags: [input.text],
    status: input.status,
  );

  @RpcMethod(name: 'byScore', path: RestMapping.get('/search/score/:score'))
  double byScore(@PathParam() double score) => score;
}

@Module(controllers: [SearchController])
final class SearchModule {
  const SearchModule();
}
