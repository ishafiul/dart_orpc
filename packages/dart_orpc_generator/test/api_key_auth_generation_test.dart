import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:test/test.dart';

import 'support/generator_test_harness.dart';

void main() {
  group('Given a controller with @ApiKeyAuth', () {
    late GeneratorBuilderRun run;

    setUpAll(() async {
      run = await runModuleBuilder(
        _source(controllerAnnotations: '@ApiKeyAuth(guard: KeyGuard)'),
      );
    });

    test('When the builder runs Then the output is valid Dart', () {
      expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
      expect(parseString(content: run.generatedOutput).errors, isEmpty);
    });

    test(
      'When the builder runs Then procedures require the API key scheme',
      () {
        expect(
          run.compactOutput,
          contains(
            'securityRequirements: [ProcedureSecurityRequirement.apiKey('
            "'apiKeyAuth', header: 'x-api-key')]",
          ),
        );
      },
    );

    test('When the builder runs Then the client method takes call options', () {
      expect(
        run.compactOutput,
        contains('Future<int> count({RpcCallOptions? options})'),
      );
    });

    test('When a procedure has no input and no output Then its client method '
        'takes only call options', () {
      expect(
        run.compactOutput,
        contains('Future<void> reset({RpcCallOptions? options}) async {'),
      );
    });
  });

  group('Given bearer and API key auth on one procedure', () {
    test('When the builder runs Then both requirements are listed', () async {
      final run = await runModuleBuilder(
        _source(
          controllerAnnotations: '@BearerAuth(guard: KeyGuard)',
          methodAnnotations:
              "@ApiKeyAuth(guard: KeyGuard, header: 'X-Partner-Key', "
              "scheme: 'partnerKey')",
        ),
      );

      expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
      expect(
        run.compactOutput,
        contains(
          "securityRequirements: [ProcedureSecurityRequirement('bearerAuth'), "
          "ProcedureSecurityRequirement.apiKey('partnerKey', "
          "header: 'x-partner-key')]",
        ),
      );
    });
  });

  group('Given auth with required: false', () {
    test('When the builder runs Then the requirements are optional', () async {
      final run = await runModuleBuilder(
        _source(
          controllerAnnotations:
              '@BearerAuth(guard: KeyGuard, required: false)',
          methodAnnotations: '@ApiKeyAuth(guard: KeyGuard, required: false)',
        ),
      );

      expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
      expect(
        run.compactOutput,
        contains(
          "securityRequirements: [ProcedureSecurityRequirement('bearerAuth', "
          "optional: true), ProcedureSecurityRequirement.apiKey('apiKeyAuth', "
          "header: 'x-api-key', optional: true)]",
        ),
      );
      expect(run.compactOutput, contains('count({RpcCallOptions? options})'));
    });

    test('When the controller requires them Then a method cannot make them '
        'optional', () async {
      final run = await runModuleBuilder(
        _source(
          controllerAnnotations:
              '@BearerAuth(guard: KeyGuard)\n@ApiKeyAuth(guard: KeyGuard)',
          methodAnnotations:
              '@BearerAuth(guard: KeyGuard, required: false)\n'
              '@ApiKeyAuth(guard: KeyGuard, required: false)',
        ),
      );

      expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
      expect(run.compactOutput, isNot(contains('optional: true')));
    });

    test('When the controller makes them optional Then a method can require '
        'them', () async {
      final run = await runModuleBuilder(
        _source(
          controllerAnnotations:
              '@BearerAuth(guard: KeyGuard, required: false)',
          methodAnnotations: '@BearerAuth(guard: KeyGuard)',
        ),
      );

      expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
      expect(
        run.compactOutput,
        contains("[ProcedureSecurityRequirement('bearerAuth')]"),
      );
    });
  });

  group('Given invalid @ApiKeyAuth declarations', () {
    for (final (name, controller, method, message) in [
      (
        'a guard missing from @UseGuards',
        '',
        '@ApiKeyAuth(guard: OtherGuard)',
        '@ApiKeyAuth on "count" needs its guard declared in @UseGuards too.',
      ),
      (
        'an invalid header',
        '',
        "@ApiKeyAuth(guard: KeyGuard, header: 'x key')",
        'has header "x key", which is not a valid HTTP header name.',
      ),
      (
        'the bearerAuth scheme',
        '',
        "@ApiKeyAuth(guard: KeyGuard, scheme: 'bearerAuth')",
        'has scheme "bearerAuth".',
      ),
      (
        'a method reusing the controller scheme for another header',
        '@ApiKeyAuth(guard: KeyGuard)',
        "@ApiKeyAuth(guard: KeyGuard, header: 'x-other')",
        'uses scheme "apiKeyAuth" for header "x-other", but its controller '
            'uses it for "x-api-key".',
      ),
    ]) {
      test('When it has $name Then the build fails', () async {
        final run = await runModuleBuilder(
          _source(controllerAnnotations: controller, methodAnnotations: method),
        );

        expect(run.succeeded, isFalse);
        expect(run.errors.join('\n'), contains(message));
      });
    }

    test('When two procedures use one scheme for different headers Then the '
        'build fails', () async {
      final run = await runModuleBuilder(
        _source(
          methodAnnotations: '@ApiKeyAuth(guard: KeyGuard)',
          otherMethodAnnotations:
              "@ApiKeyAuth(guard: KeyGuard, header: 'x-other')",
        ),
      );

      expect(run.succeeded, isFalse);
      expect(
        run.errors.join('\n'),
        contains(
          'Module "AppModule" uses the API key scheme "apiKeyAuth" for '
          'header "x-api-key" in KeyController.count and for "x-other" in '
          'KeyController.total.',
        ),
      );
    });
  });
}

String _source({
  String controllerAnnotations = '',
  String methodAnnotations = '',
  String otherMethodAnnotations = '',
}) =>
    '''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';

final class KeyGuard implements RpcGuard {
  @override
  void canActivate(RpcGuardContext context) {}
}

final class OtherGuard implements RpcGuard {
  @override
  void canActivate(RpcGuardContext context) {}
}

@Module(controllers: [KeyController], providers: [KeyGuard, OtherGuard])
final class AppModule {
  const AppModule();
}

$controllerAnnotations
@UseGuards([KeyGuard])
@Controller('key')
final class KeyController {
  $methodAnnotations
  @RpcMethod()
  int count() => 1;

  $otherMethodAnnotations
  @RpcMethod()
  int total() => 2;

  @RpcMethod()
  void reset() {}
}
''';
