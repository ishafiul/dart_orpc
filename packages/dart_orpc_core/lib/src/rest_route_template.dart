/// The rule a REST route template breaks, with a hint on how to fix it.
enum RestRouteTemplateRule {
  leadingSlash('Start the path with `/`.'),
  optionalParameter(
    'Optional parameters are not supported. Declare a second route without '
    'the segment, or use a query parameter.',
  ),
  braceParameter('Write a parameter as `:name`, not `{name}`.'),
  wildcard('Wildcards are not supported. Use a named `:param` segment.'),
  partialParameter(
    'A parameter must fill the whole segment. Move the literal into its own '
    'segment.',
  ),
  parameterName(
    'A parameter name must be an identifier (`[A-Za-z_][A-Za-z0-9_]*`).',
  ),
  duplicateParameter('Parameter names must be unique. Rename one.'),
  percentEncoded(
    'Request paths are matched decoded, so write the segment unencoded (for '
    'example `café`).',
  ),
  invalidCharacter(
    'A route segment cannot contain `?`, `#`, whitespace or control '
    'characters. Declare query values as query parameters.',
  );

  const RestRouteTemplateRule(this.hint);

  final String hint;
}

/// One non-empty segment of a [RestRouteTemplate].
sealed class RestRouteSegment {
  const RestRouteSegment();
}

/// A segment that must equal the decoded request segment.
final class RestLiteralSegment extends RestRouteSegment {
  const RestLiteralSegment(this.value);

  final String value;
}

/// A `:name` segment that binds the request segment to [name].
final class RestParameterSegment extends RestRouteSegment {
  const RestParameterSegment(this.name);

  final String name;
}

/// A REST route template, parsed by the one grammar the generator, the REST
/// router and OpenAPI share.
///
/// A template starts with `/` and is split on `/`. Empty segments, from a
/// trailing slash or `//`, are skipped: they stay in [template] but not in
/// [segments], [openApiPath] or [shape]. Each other segment is either a parameter, `:` followed
/// by an identifier (`[A-Za-z_][A-Za-z0-9_]*`) that no other segment uses, or
/// a literal without `:`, `{`, `}`, `*`, `?`, `#`, `%`, whitespace or control
/// characters. Literals may be non-ASCII; they match the decoded request path.
final class RestRouteTemplate {
  RestRouteTemplate._({
    required this.template,
    required this.segments,
    required this.parameterNames,
    required this.openApiPath,
    required this.shape,
  });

  /// Parses [template], or throws a [RestRouteTemplateException] for the first
  /// segment that breaks the grammar. [context], such as the route or
  /// procedure, prefixes the error message.
  factory RestRouteTemplate.parse(String template, {String? context}) {
    Never fail(String segment, RestRouteTemplateRule rule) =>
        throw RestRouteTemplateException(
          template: template,
          segment: segment,
          rule: rule,
          context: context,
        );

    final pieces = template.split('/');
    if (!template.startsWith('/')) {
      fail(pieces.first, RestRouteTemplateRule.leadingSlash);
    }

    final segments = <RestRouteSegment>[];
    final parameterNames = <String>[];
    for (final segment in pieces) {
      if (segment.isEmpty) continue;
      if (segment.startsWith(':')) {
        final name = segment.substring(1);
        if (name.contains('*')) {
          fail(segment, RestRouteTemplateRule.wildcard);
        }
        if (name.length > 1 && name.endsWith('?')) {
          fail(segment, RestRouteTemplateRule.optionalParameter);
        }
        if (!_identifier.hasMatch(name)) {
          fail(segment, RestRouteTemplateRule.parameterName);
        }
        if (parameterNames.contains(name)) {
          fail(segment, RestRouteTemplateRule.duplicateParameter);
        }
        parameterNames.add(name);
        segments.add(RestParameterSegment(name));
        continue;
      }
      if (segment.contains('*')) {
        fail(segment, RestRouteTemplateRule.wildcard);
      }
      if (segment.contains('{') || segment.contains('}')) {
        fail(segment, RestRouteTemplateRule.braceParameter);
      }
      if (segment.contains(':')) {
        fail(segment, RestRouteTemplateRule.partialParameter);
      }
      if (segment.contains('%')) {
        fail(segment, RestRouteTemplateRule.percentEncoded);
      }
      if (_invalidLiteral.hasMatch(segment)) {
        fail(segment, RestRouteTemplateRule.invalidCharacter);
      }
      segments.add(RestLiteralSegment(segment));
    }

    return RestRouteTemplate._(
      template: template,
      segments: List.unmodifiable(segments),
      parameterNames: List.unmodifiable(parameterNames),
      openApiPath: _join(segments, (name) => '{$name}'),
      shape: _join(segments, (_) => ':'),
    );
  }

  static String _join(
    List<RestRouteSegment> segments,
    String Function(String name) parameter,
  ) =>
      '/${segments.map((segment) => switch (segment) {
        RestLiteralSegment(:final value) => value,
        RestParameterSegment(:final name) => parameter(name),
      }).join('/')}';

  static final _identifier = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$');
  static final _invalidLiteral = RegExp(r'[\s\x00-\x1f\x7f-\x9f?#]');

  /// The template as given.
  final String template;

  /// The non-empty segments, in order.
  final List<RestRouteSegment> segments;

  /// The parameter names, in order.
  final List<String> parameterNames;

  /// The [segments] joined with `/`, each `:name` written `{name}`: the
  /// OpenAPI path key. `/items/:id/` and `/items//:id` both give
  /// `/items/{id}`, as the router matches them alike.
  final String openApiPath;

  /// The [segments] joined with `/`, each parameter written `:` whatever its
  /// name: templates with the same shape match the same request paths, so
  /// `/items/:id` and `/items/:itemId/` are both `/items/:`.
  final String shape;
}

/// A REST route template breaks the grammar of [RestRouteTemplate].
final class RestRouteTemplateException implements Exception {
  const RestRouteTemplateException({
    required this.template,
    required this.segment,
    required this.rule,
    this.context,
  });

  final String template;

  /// The first segment that breaks [rule].
  final String segment;
  final RestRouteTemplateRule rule;

  /// The route or procedure the template belongs to, when known.
  final String? context;

  String get hint => rule.hint;

  String get message =>
      '${context == null ? '' : '$context: '}Invalid REST route template '
      '"$template" at segment "$segment": $hint';

  @override
  String toString() => 'RestRouteTemplateException: $message';
}
