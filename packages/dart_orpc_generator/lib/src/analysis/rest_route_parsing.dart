import 'package:dart_orpc_core/dart_orpc_core.dart';

import '../contracts/rest_route_pattern.dart';

/// Parses a `RestMapping` path with the shared [RestRouteTemplate] grammar
/// from `dart_orpc_core`, after the usual leading-slash normalization.
///
/// Throws a [RestRouteTemplateException] for an invalid template.
RestRoutePattern parseRestRoutePattern(String rawPath) =>
    RestRoutePattern.parse(
      rawPath,
      readParameterNames: (path) =>
          RestRouteTemplate.parse(path).parameterNames,
    );
