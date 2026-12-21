import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:test/test.dart';

void main() {
  group('Given a REST route template with parameters', () {
    test('When parsed then segments and parameter names keep route order', () {
      final template = RestRouteTemplate.parse('/teams/:teamId/items/:id');

      expect(template.template, '/teams/:teamId/items/:id');
      expect(template.parameterNames, ['teamId', 'id']);
      expect(template.segments, hasLength(4));
      expect((template.segments[0] as RestLiteralSegment).value, 'teams');
      expect((template.segments[1] as RestParameterSegment).name, 'teamId');
      expect((template.segments[2] as RestLiteralSegment).value, 'items');
      expect((template.segments[3] as RestParameterSegment).name, 'id');
    });

    test('When the parsed lists are mutated then they throw', () {
      final template = RestRouteTemplate.parse('/items/:id');

      expect(
        () => template.parameterNames.add('other'),
        throwsUnsupportedError,
      );
      expect(
        () => template.segments.add(const RestLiteralSegment('x')),
        throwsUnsupportedError,
      );
    });
  });

  group('Given templates with root, trailing or repeated slashes', () {
    test('When parsed then they are valid and empty segments are skipped', () {
      expect(RestRouteTemplate.parse('/').segments, isEmpty);
      expect(RestRouteTemplate.parse('/').openApiPath, '/');
      expect(RestRouteTemplate.parse('/health').segments, hasLength(1));
      expect(RestRouteTemplate.parse('/health').parameterNames, isEmpty);

      final trailing = RestRouteTemplate.parse('/items/:id/');
      expect(trailing.segments, hasLength(2));
      expect(trailing.parameterNames, ['id']);
      expect(trailing.openApiPath, '/items/{id}');

      final repeated = RestRouteTemplate.parse('/items//:id');
      expect(repeated.segments, hasLength(2));
      expect(repeated.parameterNames, ['id']);
      expect(repeated.openApiPath, '/items/{id}');
    });
  });

  group('Given templates that break the grammar', () {
    final cases = <(String, String, RestRouteTemplateRule)>[
      ('/a/:id?', ':id?', RestRouteTemplateRule.optionalParameter),
      ('/a/:', ':', RestRouteTemplateRule.parameterName),
      ('/a/:9a', ':9a', RestRouteTemplateRule.parameterName),
      ('/a/:valid-name', ':valid-name', RestRouteTemplateRule.parameterName),
      ('/a/{id}', '{id}', RestRouteTemplateRule.braceParameter),
      ('/a/*', '*', RestRouteTemplateRule.wildcard),
      ('/a/:*', ':*', RestRouteTemplateRule.wildcard),
      ('/a/prefix-:id', 'prefix-:id', RestRouteTemplateRule.partialParameter),
      ('/a/items:batch', 'items:batch', RestRouteTemplateRule.partialParameter),
      ('/a/:id/b/:id', ':id', RestRouteTemplateRule.duplicateParameter),
      ('/a/caf%C3%A9', 'caf%C3%A9', RestRouteTemplateRule.percentEncoded),
      ('/a/%20', '%20', RestRouteTemplateRule.percentEncoded),
      ('/a/b?c', 'b?c', RestRouteTemplateRule.invalidCharacter),
      ('/a/b#c', 'b#c', RestRouteTemplateRule.invalidCharacter),
      ('/a/b c', 'b c', RestRouteTemplateRule.invalidCharacter),
      ('a/:id', 'a', RestRouteTemplateRule.leadingSlash),
    ];

    for (final (template, segment, rule) in cases) {
      test('When "$template" is parsed then it throws for ${rule.name} at '
          '"$segment"', () {
        expect(
          () => RestRouteTemplate.parse(template),
          throwsA(
            isA<RestRouteTemplateException>()
                .having((e) => e.template, 'template', template)
                .having((e) => e.segment, 'segment', segment)
                .having((e) => e.rule, 'rule', rule)
                .having((e) => e.hint, 'hint', rule.hint)
                .having((e) => e.message, 'message', contains('"$template"'))
                .having((e) => e.message, 'message', contains('"$segment"'))
                .having((e) => e.message, 'message', contains(rule.hint)),
          ),
        );
      });
    }

    test('When an empty template is parsed then it needs a leading slash', () {
      expect(
        () => RestRouteTemplate.parse(''),
        throwsA(
          isA<RestRouteTemplateException>()
              .having((e) => e.segment, 'segment', '')
              .having(
                (e) => e.rule,
                'rule',
                RestRouteTemplateRule.leadingSlash,
              ),
        ),
      );
    });

    test('When a control character is in a literal then it is rejected', () {
      expect(
        () => RestRouteTemplate.parse('/a/b\nc'),
        throwsA(
          isA<RestRouteTemplateException>().having(
            (e) => e.rule,
            'rule',
            RestRouteTemplateRule.invalidCharacter,
          ),
        ),
      );
    });

    test('When a context is given then the message starts with it', () {
      try {
        RestRouteTemplate.parse('/a/:id?', context: 'REST route GET /a/:id?');
        fail('expected a RestRouteTemplateException');
      } on RestRouteTemplateException catch (error) {
        expect(error.context, 'REST route GET /a/:id?');
        expect(
          error.message,
          'REST route GET /a/:id?: Invalid REST route template "/a/:id?" at '
          'segment ":id?": ${RestRouteTemplateRule.optionalParameter.hint}',
        );
        expect(
          error.toString(),
          'RestRouteTemplateException: ${error.message}',
        );
      }
    });

    test('When each rule is listed then each has its own hint', () {
      final hints = {
        for (final rule in RestRouteTemplateRule.values) rule.hint,
      };
      expect(hints, hasLength(RestRouteTemplateRule.values.length));
      expect(
        RestRouteTemplateRule.optionalParameter.hint,
        contains('query parameter'),
      );
      expect(RestRouteTemplateRule.braceParameter.hint, contains(':name'));
      expect(RestRouteTemplateRule.percentEncoded.hint, contains('café'));
    });
  });

  group('Given templates with non-ASCII literals or underscore names', () {
    test('When parsed then they are valid', () {
      final cafe = RestRouteTemplate.parse('/a/café');
      expect((cafe.segments[1] as RestLiteralSegment).value, 'café');

      final underscored = RestRouteTemplate.parse('/a/_x/:_id');
      expect(underscored.parameterNames, ['_id']);
    });
  });

  group('Given a template for OpenAPI', () {
    test('When converted then parameters use braces', () {
      expect(
        RestRouteTemplate.parse('/users/:userId/posts').openApiPath,
        '/users/{userId}/posts',
      );
    });
  });

  group('Given templates compared by shape', () {
    test('When only parameter names or empty segments differ then the shape '
        'is the same', () {
      expect(RestRouteTemplate.parse('/items/:id').shape, '/items/:');
      expect(RestRouteTemplate.parse('/items/:itemId/').shape, '/items/:');
      expect(RestRouteTemplate.parse('//items/:x').shape, '/items/:');
      expect(RestRouteTemplate.parse('/').shape, '/');
    });

    test('When a literal stands where a parameter does then the shape '
        'differs', () {
      expect(RestRouteTemplate.parse('/items/new').shape, '/items/new');
    });
  });
}
