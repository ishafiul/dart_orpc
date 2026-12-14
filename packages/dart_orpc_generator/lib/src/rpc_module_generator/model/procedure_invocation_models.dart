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
    this.restValue,
  });

  final String parameterName;
  final _InvocationParameterSourceKind source;
  final String typeCode;
  final String? wireName;
  final String? typeName;
  final Element? typeElement;
  final bool usesLuthor;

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
  const _ResolvedOpenApiSchemaComponent({required this.name, this.element});

  final String name;

  /// The @luthor DTO class, used to extract its schema metadata.
  final InterfaceElement? element;
}
