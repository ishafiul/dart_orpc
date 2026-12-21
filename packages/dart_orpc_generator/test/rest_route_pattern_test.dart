import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_generator/src/analysis/rest_route_parsing.dart';
import 'package:test/test.dart';

void main() {
  group('REST route patterns', () {
    test('adds a leading slash without changing published path spelling', () {
      for (final (input, expected) in [
        ('', '/'),
        ('/', '/'),
        ('items', '/items'),
        ('items/:id/', '/items/:id/'),
        ('/items//:id', '/items//:id'),
      ]) {
        expect(parseRestRoutePattern(input).path, expected);
      }
    });

    test('retains parameter occurrences in route order', () {
      final route = parseRestRoutePattern('/teams/:teamId/items/:id');
      expect(route.parameterNames, ['teamId', 'id']);
    });

    test('rejects duplicate parameter names with the core error', () {
      expect(
        () => parseRestRoutePattern('/teams/:teamId/items/:id/:id'),
        _throwsRule(RestRouteTemplateRule.duplicateParameter),
      );
    });

    test('rejects parameter names that are not whole identifiers', () {
      expect(parseRestRoutePattern('/:_id').parameterNames, ['_id']);
      expect(
        () => parseRestRoutePattern('/:_id/:9ignored/:valid-name'),
        _throwsRule(RestRouteTemplateRule.parameterName),
      );
    });

    test('literal routes and root have no parameters', () {
      expect(parseRestRoutePattern('').parameterNames, isEmpty);
      expect(parseRestRoutePattern('/health').parameterNames, isEmpty);
    });

    test(
      'collision signatures ignore parameter names and one trailing slash',
      () {
        final first = parseRestRoutePattern('items/:id');
        final second = parseRestRoutePattern('/items/:itemId/');
        expect(first.signature('get'), 'GET /items/:');
        expect(first.signature('get'), second.signature('GET'));
        expect(first.signature('POST'), isNot(first.signature('GET')));
        expect(second.path, '/items/:itemId/');
      },
    );

    test(
      'collision signatures retain literal segments and drop empty ones',
      () {
        expect(
          parseRestRoutePattern('/items/list').collisionPath,
          '/items/list',
        );
        expect(parseRestRoutePattern('/items///').collisionPath, '/items');
        expect(parseRestRoutePattern('//items//:id').collisionPath, '/items/:');
        expect(parseRestRoutePattern('/').signature('GET'), 'GET /');
      },
    );

    test('legacy embedded parameter spelling is rejected', () {
      expect(
        () => parseRestRoutePattern('/items/prefix-:id'),
        _throwsRule(RestRouteTemplateRule.partialParameter),
      );
    });

    test('parsed parameter names cannot be mutated by binding consumers', () {
      final route = parseRestRoutePattern('/items/:id');
      expect(() => route.parameterNames.add('other'), throwsUnsupportedError);
    });
  });
}

Matcher _throwsRule(RestRouteTemplateRule rule) => throwsA(
  isA<RestRouteTemplateException>().having((e) => e.rule, 'rule', rule),
);
