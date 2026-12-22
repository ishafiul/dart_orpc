import 'dto_schema_metadata.dart';
import 'json_utils.dart';
import 'rpc_error_code.dart';

enum ProcedureParameterSourceKind { rpcInput, path, query, header, body }

enum RpcProcedureKind {
  unary,
  serverStream,

  /// The client sends a stream of inputs; the server answers once.
  clientStream,

  /// Both sides stream.
  bidiStream;

  /// Whether the client sends a stream of inputs, which only a transport
  /// with client-to-server messages, such as WebSocket, can carry.
  bool get hasInputStream => this == clientStream || this == bidiStream;
}

enum RestResponseKind { json, sse }

/// Named security requirement declared by an RPC procedure.
final class ProcedureSecurityRequirement {
  /// A requirement for the scheme [schemeName], such as `bearerAuth` for
  /// `@BearerAuth`.
  const ProcedureSecurityRequirement(this.schemeName, {this.optional = false})
    : apiKeyHeader = null;

  /// An API key in the request header [header], from `@ApiKeyAuth`.
  const ProcedureSecurityRequirement.apiKey(
    this.schemeName, {
    required String header,
    this.optional = false,
  }) : apiKeyHeader = header;

  final String schemeName;

  /// The header that carries the API key, for an API key requirement.
  final String? apiKeyHeader;

  /// Whether calls without the credential are accepted as anonymous, from
  /// `required: false`.
  final bool optional;
}

final class ProcedureParameterMetadata {
  const ProcedureParameterMetadata({
    required this.parameterName,
    required this.wireName,
    required this.source,
    required this.typeCode,
    this.valueType,
    this.format,
    bool? required,
    this.constraints = const DtoFieldConstraints(),
    this.defaultValue,
  }) : _required = required;

  final String parameterName;
  final String wireName;
  final ProcedureParameterSourceKind source;
  final String typeCode;

  /// The JSON type a path, query or header value stands for, described like
  /// a DTO field: an enum's values, or a list for a repeated query
  /// parameter. `null` when [typeCode] alone describes it.
  final DtoFieldType? valueType;

  /// The string format of the value, or of each element of a list, such as
  /// [DtoStringFormat.dateTime] for a `DateTime`.
  final DtoStringFormat? format;

  final bool? _required;

  /// Whether the request must carry the value. A path parameter always
  /// must. Otherwise, when the constructor was not told, it must unless
  /// [typeCode] is nullable; a DTO field bound to a query parameter or
  /// header must unless the DTO lets it be absent, such as a field with a
  /// default.
  bool get required =>
      source == ProcedureParameterSourceKind.path ||
      (_required ?? !typeCode.trim().endsWith('?'));

  /// The constraints of the DTO field the value fills, such as `@HasMin(1)`;
  /// empty for a method parameter.
  final DtoFieldConstraints constraints;

  /// The JSON value used when the request omits the parameter, from the DTO
  /// field's default; `null` when it has none.
  final Object? defaultValue;
}

final class RestProcedureMetadata {
  const RestProcedureMetadata({
    required this.method,
    required this.path,
    this.responseKind = RestResponseKind.json,
    this.statusCode,
    this.headers = const {},
  });

  final String method;
  final String path;
  final RestResponseKind responseKind;
  final int? statusCode;
  final Map<String, String> headers;
}

/// An error a procedure declares in `RpcMethod.errors`.
final class ProcedureErrorMetadata {
  const ProcedureErrorMetadata(this.code, {this.detailsTypeCode, this.message});

  final RpcErrorCode code;

  /// The DTO sent as `error.details`, for an `@RpcError` class; `null` for a
  /// bare code.
  final String? detailsTypeCode;

  /// The `@RpcError` default message, when there is one.
  final String? message;
}

/// An example call of a procedure, from `RpcMethod.examples`.
final class ProcedureExampleMetadata {
  const ProcedureExampleMetadata(
    this.name, {
    this.summary,
    this.input,
    this.output,
  });

  /// Unique among the procedure's examples.
  final String name;
  final String? summary;

  /// The whole input as JSON, including the fields a REST mapping takes from
  /// the path, query or headers; `null` when the example has none.
  final Object? input;

  /// The output as JSON, or one event of a stream; `null` when the example
  /// has none.
  final Object? output;
}

final class ProcedureCustomMetadata {
  const ProcedureCustomMetadata({required this.key, required this.value});

  final String key;
  final JsonObject value;
}

final class ProcedureMetadata {
  const ProcedureMetadata({
    required this.rpcMethod,
    required this.controllerNamespace,
    required this.methodName,
    required this.outputTypeCode,
    this.kind = RpcProcedureKind.unary,
    this.path,
    this.inputTypeCode,
    this.summary,
    this.description,
    this.deprecation,
    this.examples = const [],
    this.tags = const [],
    this.guardTypes = const [],
    this.securityRequirements = const [],
    this.errors = const [],
    this.resumeCursorKey,
    List<ProcedureCustomMetadata> customMetadata = const [],
    List<ProcedureParameterMetadata> parameters = const [],
  }) : _customMetadata = customMetadata,
       _parameters = parameters;

  final String rpcMethod;
  final String controllerNamespace;
  final String methodName;
  final RpcProcedureKind kind;
  final RestProcedureMetadata? path;
  final String? inputTypeCode;
  final String outputTypeCode;

  /// A one-line title for the procedure, such as `Create a todo`.
  final String? summary;
  final String? description;

  /// The message of the method's `@Deprecated`; `null` when the procedure is
  /// not deprecated.
  final String? deprecation;

  /// Example calls, from `RpcMethod.examples`.
  final List<ProcedureExampleMetadata> examples;
  final List<String> tags;
  final List<String> guardTypes;
  final List<ProcedureSecurityRequirement> securityRequirements;

  /// The errors declared in `RpcMethod.errors`, in declaration order. The
  /// framework's own errors, such as `BAD_REQUEST` for invalid input, are
  /// not listed.
  final List<ProcedureErrorMetadata> errors;

  /// For a resumable server stream, the JSON key of each event that holds
  /// its cursor, from `@ResumableStream`; otherwise `null`.
  ///
  /// Transports send the cursor with each event, and a client that
  /// reconnects passes the last one back as the handler's
  /// `RpcContext.resumeCursor`.
  final String? resumeCursorKey;
  final List<ProcedureCustomMetadata> _customMetadata;
  final List<ProcedureParameterMetadata> _parameters;

  // Weak keys retain const construction without a permanent global cache.
  static final _prepared = Expando<_PreparedProcedureMetadata>();
  _PreparedProcedureMetadata get _index => _prepared[this] ??=
      _PreparedProcedureMetadata(_parameters, _customMetadata);

  /// Collections become immutable snapshots on preparation or first use.
  List<ProcedureCustomMetadata> get customMetadata => _index.customMetadata;
  List<ProcedureParameterMetadata> get parameters => _index.parameters;

  void prepare() {
    _index;
  }

  Iterable<ProcedureCustomMetadata> metadataEntries(String key) =>
      _index.byKey[key] ?? const [];

  Iterable<JsonObject> metadataValues(String key) =>
      metadataEntries(key).map((metadata) => metadata.value);

  JsonObject? firstMetadataValue(String key) => _index.byKey[key]?.first.value;
}

final class ProcedureMetadataRegistry {
  ProcedureMetadataRegistry(Iterable<ProcedureMetadata> procedures)
    : _procedures = _indexProcedures(procedures);

  final Map<String, ProcedureMetadata> _procedures;

  Iterable<String> get methods => _procedures.keys;
  Iterable<ProcedureMetadata> get procedures => _procedures.values;

  ProcedureMetadata? operator [](String rpcMethod) => _procedures[rpcMethod];

  static Map<String, ProcedureMetadata> _indexProcedures(
    Iterable<ProcedureMetadata> procedures,
  ) {
    final indexed = <String, ProcedureMetadata>{};

    for (final procedure in procedures) {
      if (indexed.containsKey(procedure.rpcMethod)) {
        throw StateError(
          'Duplicate procedure metadata "${procedure.rpcMethod}".',
        );
      }

      procedure.prepare();
      indexed[procedure.rpcMethod] = procedure;
    }

    return Map.unmodifiable(indexed);
  }
}

final class _PreparedProcedureMetadata {
  _PreparedProcedureMetadata(
    List<ProcedureParameterMetadata> parameters,
    List<ProcedureCustomMetadata> customMetadata,
  ) : parameters = List.unmodifiable(parameters),
      customMetadata = List.unmodifiable(customMetadata) {
    final grouped = <String, List<ProcedureCustomMetadata>>{};
    for (final metadata in this.customMetadata) {
      grouped.putIfAbsent(metadata.key, () => []).add(metadata);
    }
    byKey = {
      for (final entry in grouped.entries)
        entry.key: List<ProcedureCustomMetadata>.unmodifiable(entry.value),
    };
  }
  final List<ProcedureParameterMetadata> parameters;
  final List<ProcedureCustomMetadata> customMetadata;
  late final Map<String, List<ProcedureCustomMetadata>> byKey;
}
