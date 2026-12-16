part of '../../rpc_module_generator.dart';

final class _ResolvedDtoField {
  const _ResolvedDtoField({
    required this.name,
    required this.jsonKey,
    required this.typeCode,
    required this.type,
    this.defaultSource,
    this.defaultWireName,
    this.schema,
  });

  final String name;

  /// The field's key in the DTO's JSON, after json_serializable renames.
  final String jsonKey;
  final String typeCode;
  final DartType type;
  final String? defaultSource;
  final String? defaultWireName;

  /// The field's schema metadata: whether input must carry it, its
  /// constraints and default. `null` when the DTO has no schema.
  final DtoFieldMetadata? schema;
}

final class _ResolvedDtoFieldBinding {
  const _ResolvedDtoFieldBinding({required this.source, this.wireName});

  final String source;
  final String? wireName;
}

final class _ResolvedDtoFieldBuilder {
  _ResolvedDtoFieldBuilder({
    required this.name,
    required this.jsonKey,
    required this.typeCode,
    required this.type,
    this.schema,
  });

  final String name;
  final String jsonKey;
  final String typeCode;
  final DartType type;
  final DtoFieldMetadata? schema;
  String? defaultSource;
  String? defaultWireName;

  void applyBinding(
    _ResolvedDtoFieldBinding binding, {
    required String methodName,
    required Element element,
  }) {
    final nextWireName = binding.wireName ?? name;
    if (defaultSource != null) {
      if (defaultSource != binding.source || defaultWireName != nextWireName) {
        throw InvalidGenerationSourceError(
          'REST-enabled RPC method "$methodName" found conflicting source annotations for DTO field "$name".',
          element: element,
        );
      }
      return;
    }
    defaultSource = binding.source;
    defaultWireName = nextWireName;
  }

  _ResolvedDtoField build() {
    return _ResolvedDtoField(
      name: name,
      jsonKey: jsonKey,
      typeCode: typeCode,
      type: type,
      defaultSource: defaultSource,
      defaultWireName: defaultWireName,
      schema: schema,
    );
  }
}

final class _ResolvedRestInputField {
  const _ResolvedRestInputField({
    required this.name,
    required this.jsonKey,
    required this.typeCode,
    required this.wireName,
    this.value,
    this.schema,
  });

  final String name;
  final String jsonKey;
  final String typeCode;
  final String wireName;

  /// The DTO field's schema metadata, when it has one.
  final DtoFieldMetadata? schema;

  /// What a path, query or header value decodes into; `null` for a body
  /// field, which arrives as JSON.
  final _RestValue? value;
}

final class _ResolvedRpcInputField {
  const _ResolvedRpcInputField({
    required this.fieldName,
    required this.wireName,
    required this.source,
  });

  final String fieldName;
  final String wireName;
  final String source;
}

final class _ResolvedRpcInputDetails {
  const _ResolvedRpcInputDetails({
    required this.path,
    required this.query,
    required this.headers,
    required this.body,
  });

  final List<_ResolvedRpcInputField> path;
  final List<_ResolvedRpcInputField> query;
  final List<_ResolvedRpcInputField> headers;
  final List<_ResolvedRpcInputField> body;
}

enum _ResolvedRestRpcInputMode { query, body }

final class _ResolvedRestRpcInput {
  const _ResolvedRestRpcInput({
    required this.parameterName,
    required this.mode,
    required this.pathFields,
    required this.queryFields,
    required this.headerFields,
    required this.bodyFields,
    required this.metadataParameters,
    this.wholeBody = false,
  });

  final String parameterName;
  final _ResolvedRestRpcInputMode mode;

  /// Whether the whole JSON body is the input, as for a union DTO, whose
  /// fields depend on the variant and cannot be bound one by one.
  final bool wholeBody;
  final List<_ResolvedRestInputField> pathFields;
  final List<_ResolvedRestInputField> queryFields;
  final List<_ResolvedRestInputField> headerFields;
  final List<_ResolvedRestInputField> bodyFields;
  final List<_ResolvedParameter> metadataParameters;
}
