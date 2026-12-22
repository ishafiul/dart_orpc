import 'package:test/test.dart';

import 'support/generator_test_harness.dart';

/// Package `harness`, whose public library exposes only part of its `src/`.
const _harness = {
  'harness|lib/harness.dart': '''
export 'src/llm.dart' show LlmClient;
export 'src/report.dart';
export 'src/usage.dart' show Usage;
''',
  'harness|lib/src/llm.dart': '''
abstract interface class LlmClient {}

final class LlmInternals {}
''',
  'harness|lib/src/report.dart': '''
enum ReportKind { daily }

class Report {
  const Report({required this.kind});
  factory Report.fromJson(Map<String, dynamic> json) =>
      const Report(kind: ReportKind.daily);
  final ReportKind kind;
  Map<String, dynamic> toJson() => {'kind': kind.name};
}
''',
  'harness|lib/src/usage.dart': r'''
class Usage {
  const Usage({required this.tokens});
  factory Usage.fromJson(Map<String, dynamic> json) => const Usage(tokens: 1);
  final int tokens;
  Map<String, dynamic> toJson() => {'tokens': tokens};
}

final $UsageHelper = 1;
''',
};

const _annotations =
    "import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';";

/// The import and export directives generated for [source].
Future<List<String>> _directives(
  String source, {
  Map<String, String> additionalSources = const {},
}) async {
  final run = await runModuleBuilder(
    source,
    additionalSources: additionalSources,
    packageSources: _harness,
  );
  expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
  return [
    for (final match in RegExp(
      "^(import|export) '[^;]+;",
      multiLine: true,
    ).allMatches(run.generatedOutput))
      match[0]!.replaceAll(RegExp(r'\s+'), ' '),
  ];
}

/// A module that provides `LlmClient`, importing it through [import].
String _llmModule(String import, {String type = 'LlmClient'}) =>
    '''
library example;

$_annotations
import '$import';

final class FakeLlm implements $type {}

@Module(bindings: [
  RpcProviderBinding.useClass(provide: $type, useClass: FakeLlm),
])
final class AppModule {
  const AppModule();
}
''';

String _procedure(String type) =>
    '''
library example;

$_annotations
import 'package:harness/harness.dart';

@Controller('stats')
final class StatsController {
  @RpcMethod()
  $type latest() => throw UnimplementedError();
}

@Module(controllers: [StatsController])
final class AppModule {
  const AppModule();
}
''';

void main() {
  group('Given a provider type under lib/src of another package', () {
    test('When the module imports it through a public library Then generated '
        'code does too, and shows only that type', () async {
      final directives = await _directives(
        _llmModule('package:harness/harness.dart'),
      );

      expect(
        directives,
        contains("import 'package:harness/harness.dart' show LlmClient;"),
      );
      expect(directives.join('\n'), isNot(contains('harness/src/')));
    });

    test('When the module imports it with a prefix Then the public library is '
        'still used', () async {
      final directives = await _directives(
        _llmModule(
          "package:harness/harness.dart' as harness show LlmClient; //",
          type: 'harness.LlmClient',
        ),
      );

      expect(
        directives,
        contains("import 'package:harness/harness.dart' show LlmClient;"),
      );
    });

    test('When only an imported module imports it Then the library of that '
        'import is used', () async {
      final directives = await _directives(
        '''
library example;

$_annotations
import 'llm_module.dart';

@Module(imports: [LlmModule])
final class AppModule {
  const AppModule();
}
''',
        additionalSources: {
          'lib/llm_module.dart':
              '''
$_annotations
import 'package:harness/harness.dart';

final class FakeLlm implements LlmClient {}

@Module(
  bindings: [
    RpcProviderBinding.useClass(provide: LlmClient, useClass: FakeLlm),
  ],
  exports: [LlmClient],
)
final class LlmModule {
  const LlmModule();
}
''',
        },
      );

      expect(
        directives,
        contains("import 'package:harness/harness.dart' show LlmClient;"),
      );
      expect(directives.join('\n'), isNot(contains('harness/src/')));
    });

    test('When the module imports the private library itself Then generated '
        'code keeps that import', () async {
      final directives = await _directives(
        _llmModule('package:harness/src/llm.dart'),
      );

      expect(directives, contains("import 'package:harness/src/llm.dart';"));
    });
  });

  group('Given a procedure type under lib/src of another package', () {
    test('When the public library exposes everything next to it Then it is '
        'imported and exported from there', () async {
      final directives = await _directives(_procedure('Report'));

      expect(
        directives,
        containsAll([
          "import 'package:harness/harness.dart' show Report, ReportKind;",
          "export 'package:harness/harness.dart' show Report, ReportKind;",
        ]),
      );
      expect(directives.join('\n'), isNot(contains('harness/src/')));
    });

    test('When the public library hides a name next to it Then its own library '
        'is used, since generated code may need that name', () async {
      final directives = await _directives(_procedure('Usage'));

      expect(
        directives,
        containsAll([
          "import 'package:harness/src/usage.dart';",
          "export 'package:harness/src/usage.dart';",
        ]),
      );
    });
  });
}
