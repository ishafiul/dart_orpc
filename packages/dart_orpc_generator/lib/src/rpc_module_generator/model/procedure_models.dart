part of '../../rpc_module_generator.dart';

final class _ControllerBinding {
  const _ControllerBinding({
    required this.typeName,
    required this.instanceName,
    required this.creationExpression,
    required this.controllerElement,
    required this.clientClassName,
    required this.clientGetterName,
    required this.procedures,
  });

  final String typeName;
  final String instanceName;

  /// Builds the controller, for example `TodoController(todoService)`.
  final String creationExpression;
  final InterfaceElement controllerElement;
  final String clientClassName;
  final String clientGetterName;
  final List<_ResolvedProcedure> procedures;

  List<_ResolvedProcedure> get rpcCompatibleProcedures => procedures
      .where((procedure) => procedure.supportsRpcGeneration)
      .toList(growable: false);
}

/// A provider a procedure uses by type: a guard or an interceptor.
final class _ResolvedProviderReference {
  const _ResolvedProviderReference({
    required this.typeKey,
    required this.typeName,
    required this.variableName,
  });

  final String typeKey;
  final String typeName;
  final String variableName;
}

/// An annotation that lists provider types a procedure runs through.
enum _ProviderListAnnotation {
  useGuards(
    annotationName: 'UseGuards',
    field: 'guards',
    noun: 'guard',
    requirement: 'implement RpcGuard',
  ),
  useInterceptors(
    annotationName: 'UseInterceptors',
    field: 'interceptors',
    noun: 'interceptor',
    requirement: 'extend ProcedureInterceptor',
  );

  const _ProviderListAnnotation({
    required this.annotationName,
    required this.field,
    required this.noun,
    required this.requirement,
  });

  final String annotationName;
  final String field;

  /// What an entry is, in messages.
  final String noun;

  /// What an entry must do to be one, in messages.
  final String requirement;

  /// Whether [type] is what the annotation lists.
  bool accepts(InterfaceType type) => switch (this) {
    useGuards => _rpcGuardChecker,
    useInterceptors => _procedureInterceptorChecker,
  }.isAssignableFromType(type);

  /// The entries of each such annotation on [element].
  Iterable<DartObject> entriesOn(Element element) sync* {
    final checker = switch (this) {
      useGuards => _useGuardsChecker,
      useInterceptors => _useInterceptorsChecker,
    };
    for (final annotation in checker.annotationsOfExact(element)) {
      final entries = ConstantReader(annotation).read(field);
      if (entries.isList) yield* entries.listValue;
    }
  }
}

final class _ResolvedCustomMetadata {
  const _ResolvedCustomMetadata({required this.key, required this.value});

  final String key;
  final JsonObject value;
}

final class _GeneratedContainerMember {
  const _GeneratedContainerMember({required this.typeName, required this.name});

  final String typeName;
  final String name;
}

final class _ComposedRpcClientGetter {
  const _ComposedRpcClientGetter({
    required this.controllerTypeName,
    required this.clientClassName,
    required this.clientGetterName,
    required this.initializerExpression,
  });

  /// The controller this getter exposes. Two getters for the same controller
  /// reach it through different imports and are interchangeable.
  final String controllerTypeName;
  final String clientClassName;
  final String clientGetterName;
  final String initializerExpression;
}

final class _ResolvedProcedure {
  const _ResolvedProcedure({
    required this.controllerNamespace,
    required this.methodName,
    required this.rpcMethod,
    required this.guardBindings,
    this.bearerAuth,
    this.interceptorBindings = const [],
    this.apiKeyAuth,
    this.resumeCursorKey,
    required this.customMetadata,
    required this.parameters,
    required this.restInvocationParameters,
    this.restRpcInput,
    required this.hasInput,
    this.path,
    this.inputTypeCode,
    this.inputTypeName,
    this.inputTypeElement,
    this.inputParameterName,
    this.summary,
    this.description,
    this.deprecation,
    this.examples = const [],
    this.tags = const [],
    this.errors = const [],
    required this.inputUsesLuthor,
    this.inputMetadataDto,
    required this.outputType,
    this.outputMetadataDto,
    required this.outputTypeCode,
    required this.outputIsList,
    required this.outputItemTypeCode,
    required this.outputTypeName,
    required this.outputTypeElement,
    required this.outputUsesLuthor,
    required this.outputCodecKind,
    required this.outputIsJsonBytes,
    required this.returnsFuture,
    required this.isStream,
    this.takesInputStream = false,
    required this.supportsRpcGeneration,
    required this.serverInvocationArguments,
  });

  final String controllerNamespace;
  final String methodName;
  final String rpcMethod;
  final List<_ResolvedProviderReference> guardBindings;
  final List<_ResolvedProviderReference> interceptorBindings;

  /// The `@BearerAuth` of the method or its controller.
  final _ResolvedBearerAuth? bearerAuth;

  /// The `@ApiKeyAuth` of the method or its controller.
  final _ResolvedApiKeyAuth? apiKeyAuth;

  /// Whether the generated client method takes `RpcCallOptions`, for a
  /// bearer token or API key header per call.
  bool get acceptsCallOptions => bearerAuth != null || apiKeyAuth != null;

  /// The wire name of the stream event field `@ResumableStream` names.
  final String? resumeCursorKey;
  final List<_ResolvedCustomMetadata> customMetadata;
  final _ResolvedPathMapping? path;
  final List<_ResolvedParameter> parameters;
  final List<_ResolvedInvocationParameter> restInvocationParameters;
  final _ResolvedRestRpcInput? restRpcInput;
  final bool hasInput;
  final String? inputTypeCode;
  final String? inputTypeName;
  final Element? inputTypeElement;
  final String? inputParameterName;
  final String? summary;
  final String? description;

  /// The message of the method's `@Deprecated`, if it has one.
  final String? deprecation;
  final List<ProcedureExampleMetadata> examples;
  final List<String> tags;
  final List<_ResolvedProcedureError> errors;
  final bool inputUsesLuthor;

  /// The input type, when it is validated from its schema metadata.
  final InterfaceType? inputMetadataDto;

  /// The output type, or each event's type for a stream.
  final DartType outputType;

  final String outputTypeCode;

  /// Whether [outputType] is a `List`. The other output fields, except
  /// [outputTypeCode], then describe its items.
  final bool outputIsList;

  /// The type code of each item of a list, else [outputTypeCode].
  final String outputItemTypeCode;

  /// The output or item type, when it is validated from its schema metadata.
  final InterfaceType? outputMetadataDto;
  final String outputTypeName;
  final Element? outputTypeElement;
  final bool outputUsesLuthor;
  final _OutputCodecKind outputCodecKind;

  /// Whether the DTO output implements `RpcJsonBytes`, so it is passed
  /// through as is and the transport writes its bytes.
  final bool outputIsJsonBytes;
  final bool returnsFuture;

  /// Whether running the method gives a Future: always inside interceptors.
  bool get handlerReturnsFuture =>
      returnsFuture || (!isStream && interceptorBindings.isNotEmpty);
  final bool isStream;

  /// Whether the `@RpcInput` parameter is a `Stream<T>`: the procedure is a
  /// client stream, or bidirectional when [isStream] too. The input fields
  /// then describe each streamed input.
  final bool takesInputStream;
  final bool supportsRpcGeneration;

  /// The `RpcProcedureKind` constant this procedure is.
  String get kindName => switch ((takesInputStream, isStream)) {
    (false, false) => 'unary',
    (false, true) => 'serverStream',
    (true, false) => 'clientStream',
    (true, true) => 'bidiStream',
  };
  final String serverInvocationArguments;

  bool get isVoid => outputCodecKind == _OutputCodecKind.voidValue;

  String get metadataOutputTypeCode => isVoid ? 'void' : outputTypeCode;

  List<String> get guardTypeNames => [
    for (final guardBinding in guardBindings) guardBinding.typeName,
  ];
}

/// A `@BearerAuth` declaration.
final class _ResolvedBearerAuth {
  const _ResolvedBearerAuth({required this.required});

  final bool required;
}

/// An `@ApiKeyAuth` declaration.
final class _ResolvedApiKeyAuth {
  const _ResolvedApiKeyAuth({
    required this.scheme,
    required this.header,
    required this.required,
  });

  final String scheme;

  /// The header name, in lower case.
  final String header;

  final bool required;
}

/// An error declared in `RpcMethod.errors`.
final class _ResolvedProcedureError {
  const _ResolvedProcedureError({
    required this.wireName,
    required this.statusCode,
    this.builtInName,
    this.detailsElement,
    this.message,
  });

  final String wireName;
  final int statusCode;

  /// The `RpcErrorCode` constant of a built-in code, such as `notFound`.
  final String? builtInName;

  /// The `@RpcError` class sent as details.
  final ClassElement? detailsElement;

  /// The `@RpcError` default message.
  final String? message;

  /// How a duplicate-code error describes this declaration.
  String get describe => switch (detailsElement) {
    final details? => '${details.displayName} (status $statusCode)',
    null => 'a code with status $statusCode',
  };
}

enum _OutputCodecKind { dto, jsonValue, voidValue }

final class _ResolvedParameter {
  const _ResolvedParameter({
    required this.parameterName,
    required this.wireName,
    required this.source,
    required this.typeCode,
    this.restValue,
    this.schema,
  });

  final String parameterName;
  final String wireName;
  final ProcedureParameterSourceKind source;
  final String typeCode;

  /// What a path, query or header value decodes into, for OpenAPI.
  final _RestValue? restValue;

  /// The schema metadata of the DTO field the value fills, for OpenAPI:
  /// whether it is required, its constraints and default. `null` for a
  /// method parameter.
  final DtoFieldMetadata? schema;
}
