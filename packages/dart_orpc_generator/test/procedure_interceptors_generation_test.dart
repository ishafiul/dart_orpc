import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:test/test.dart';

import 'support/generator_test_harness.dart';

void main() {
  group('Given interceptors on a controller and its methods', () {
    late GeneratorBuilderRun run;

    setUpAll(() async {
      run = await runModuleBuilder(
        _source(
          controllerAnnotation: '@UseInterceptors([Outer])',
          methods: '''
  @UseInterceptors([Inner, Outer])
  @RpcMethod(path: RestMapping.get('/count'))
  int count(RpcContext context) => 1;

  @RpcMethod()
  Stream<int> watch() => Stream.value(1);

  @RpcMethod()
  void reset() {}
''',
        ),
      );
    });

    test('When the builder runs Then the output is valid Dart', () {
      expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
      expect(parseString(content: run.generatedOutput).errors, isEmpty);
    });

    test('When a method runs through both Then each runs once, the '
        "controller's outermost, for RPC and REST", () {
      final invocation = RegExp(
        r'runProcedureInterceptors<int>\(\[container\.outer, container\.inner\], '
        r'rpcContext: context, '
        r"procedure: metadataRegistry\['a\.count'\]!, "
        r'handler: \(context\) => container\.appController\.count\(context\)\)',
      );

      expect(invocation.allMatches(run.compactOutput), hasLength(2));
    });

    test('When a method streams Then the stream runner is used', () {
      expect(
        run.compactOutput,
        contains('runProcedureStreamInterceptors<int>([container.outer]'),
      );
    });

    test('When a method returns nothing Then its handler awaits it', () {
      expect(
        run.compactOutput,
        contains(
          'handler: (context, input) async { '
          'await runProcedureInterceptors<void>([container.outer]',
        ),
      );
    });
  });

  test('Given no interceptors When the builder runs Then handlers call the '
      'controller directly', () async {
    final run = await runModuleBuilder(
      _source(methods: '@RpcMethod() int count() => 1;'),
    );

    expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
    expect(run.compactOutput, isNot(contains('runProcedureInterceptors')));
  });

  test('Given an interceptor nothing provides When the builder runs Then the '
      'app takes it as an external dependency', () async {
    final run = await runModuleBuilder(
      _source(
        providers: '[Outer]',
        methods: '@UseInterceptors([Inner]) @RpcMethod() int count() => 1;',
      ),
    );

    expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
    expect(run.compactOutput, contains('required Inner inner'));
  });

  group('Given an invalid @UseInterceptors entry', () {
    for (final (name, entry, message) in [
      (
        'a class that is not an interceptor',
        'String',
        'method "AppController.count" declares "String" in '
            '@UseInterceptors, but it does not extend ProcedureInterceptor.',
      ),
      (
        'a type that is not a class',
        'void Function()',
        'method "AppController.count" declares a @UseInterceptors entry that '
            'is not a class type.',
      ),
    ]) {
      test('When it is $name Then the build fails', () async {
        final run = await runModuleBuilder(
          _source(
            declarations: 'typedef Entry = $entry;',
            methods: '@UseInterceptors([Entry]) @RpcMethod() int count() => 1;',
          ),
        );

        expect(run.succeeded, isFalse);
        expect(run.errors.join('\n'), contains(message));
      });
    }
  });
}

String _source({
  required String methods,
  String controllerAnnotation = '',
  String providers = '[Outer, Inner]',
  String declarations = '',
}) =>
    '''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';

$declarations

final class Outer extends ProcedureInterceptor {
  const Outer();
}

final class Inner extends ProcedureInterceptor {
  const Inner();
}

@Module(controllers: [AppController], providers: $providers)
final class AppModule {
  const AppModule();
}

@Controller('a')
$controllerAnnotation
final class AppController {
$methods
}
''';
