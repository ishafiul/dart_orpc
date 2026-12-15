part of '../../rpc_module_generator.dart';

enum _InvocationParameterSourceKind {
  context,
  rpcInput,
  path,
  query,
  header,
  body,
}

final class _ResolvedInvocationParameter {
  const _ResolvedInvocationParameter({
    required this.parameterName,
    required this.source,
    required this.typeCode,
    required this.wireName,
    required this.typeName,
    required this.typeElement,
    required this.usesLuthor,
    this.metadataDto,
    this.restValue,
  });

  final String parameterName;
  final _InvocationParameterSourceKind source;
  final String typeCode;
  final String? wireName;
  final String? typeName;
  final Element? typeElement;
  final bool usesLuthor;

  /// The parameter's type, when it is validated from its schema metadata.
  final InterfaceType? metadataDto;

  /// What a `@PathParam` or `@QueryParam` value decodes into.
  final _RestValue? restValue;
}

final class _ResolvedPathMapping {
  const _ResolvedPathMapping({
    required this.method,
    required this.route,
    required this.isSse,
    this.statusCode,
    this.headers = const {},
  });

  final String method;
  final RestRoutePattern route;
  String get path => route.path;
  final bool isSse;
  final int? statusCode;
  final Map<String, String> headers;
}

final class _ResolvedOpenApiSchemaComponent {
  const _ResolvedOpenApiSchemaComponent({required this.name, this.type});

  final String name;

  /// The DTO type whose schema metadata is extracted: a @luthor class, a
  /// union or a generic DTO instance.
  final InterfaceType? type;
}
