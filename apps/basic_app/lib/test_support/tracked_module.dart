import 'package:dart_orpc/dart_orpc.dart';
import 'package:json_annotation/json_annotation.dart';

part 'tracked_module.g.dart';

const trackedValue = 'tracked';
const trackedKey = RpcContextKey<String>('basic_app.tracked');
const _cachedMetadataKey = 'cached';
const _missingItemMessage = 'No such item.';

@RpcMetadata(_cachedMetadataKey)
final class Cached {
  const Cached();
}

enum CallPhase { started, returned, failed, opened, closed }

typedef CallEvent = (String method, CallPhase phase, Object? value);

Object? _inputValue(ProcedureInterceptorContext context) =>
    switch (context.input) {
      TrackedDto(:final value) => value,
      final input => input,
    };

final class TrackingInterceptor extends ProcedureInterceptor {
  final events = <CallEvent>[];

  @override
  Future<O> intercept<O>(
    ProcedureInterceptorContext context,
    Future<O> Function() next,
  ) async {
    context.bind(trackedKey, trackedValue);
    final method = context.procedure.rpcMethod;
    events.add((method, CallPhase.started, _inputValue(context)));
    try {
      final output = await next();
      events.add((method, CallPhase.returned, output));
      return output;
    } on RpcException catch (error) {
      events.add((method, CallPhase.failed, error.code));
      rethrow;
    }
  }

  @override
  Stream<O> interceptStream<O>(
    ProcedureInterceptorContext context,
    Stream<O> Function() next,
  ) async* {
    context.bind(trackedKey, trackedValue);
    final method = context.procedure.rpcMethod;
    events.add((method, CallPhase.opened, _inputValue(context)));
    try {
      yield* next();
    } finally {
      events.add((method, CallPhase.closed, null));
    }
  }
}

final class CacheInterceptor extends ProcedureInterceptor {
  final _results = <Object, Object?>{};

  @override
  Future<O> intercept<O>(
    ProcedureInterceptorContext context,
    Future<O> Function() next,
  ) async {
    final procedure = context.procedure;
    if (procedure.firstMetadataValue(_cachedMetadataKey) == null) return next();
    final key = (procedure.rpcMethod, _inputValue(context));
    if (_results[key] case final O cached) return cached;
    return _results[key] = await next();
  }
}

@luthor
@JsonSerializable()
final class TrackedDto {
  const TrackedDto({required this.value});

  factory TrackedDto.fromJson(Map<String, Object?> json) =>
      _$TrackedDtoFromJson(json);

  final int value;

  Map<String, Object?> toJson() => _$TrackedDtoToJson(this);
}

@Controller('tracked')
@UseInterceptors([TrackingInterceptor])
final class TrackedController {
  var _calls = 0;

  @Cached()
  @UseInterceptors([CacheInterceptor])
  @RpcMethod(path: RestMapping.post('/tracked/count'))
  int count(@RpcInput() TrackedDto input) => input.value + ++_calls;

  @RpcMethod(path: RestMapping.get('/tracked/binding'))
  String binding(RpcContext context) => context.requireBinding(trackedKey);

  @RpcMethod()
  void clear() {
    _calls = 0;
  }

  @RpcMethod(path: RestMapping.get('/tracked/items/:id'))
  Future<int> item(@PathParam('id') int id) async => id;

  @RpcMethod()
  Future<int> fail() async => throw RpcException.notFound(_missingItemMessage);

  @RpcMethod(path: RestMapping.sse('/tracked/ticks'))
  Stream<String> ticks(RpcContext context) =>
      Stream.value(context.requireBinding(trackedKey));

  @RpcMethod()
  Future<int> sum(@RpcInput() Stream<TrackedDto> inputs) =>
      inputs.fold(0, (total, input) => total + input.value);

  @RpcMethod()
  Stream<int> double(@RpcInput() Stream<TrackedDto> inputs) =>
      inputs.map((input) => input.value * 2);
}

@Module(
  controllers: [TrackedController],
  providers: [TrackingInterceptor, CacheInterceptor],
)
final class TrackedModule {
  const TrackedModule();
}
