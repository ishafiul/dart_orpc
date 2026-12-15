import 'package:test/test.dart';

import 'support/generator_test_harness.dart';

void main() {
  group('Root client naming', () {
    test('keeps the default name when nothing in scope uses it', () async {
      final run = await runModuleBuilder('''
import 'package:dart_orpc/dart_orpc.dart';
final class Store {}
@Module(providers: [Store])
final class ShopModule { const ShopModule(); }
''');
      expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
      expect(run.compactOutput, contains('class ShopClient '));
    });

    test('avoids a provider type from another library', () async {
      final run = await runModuleBuilder(
        '''
import 'package:dart_orpc/dart_orpc.dart';
import 'llm.dart';
LlmClient createLlmClient() => LlmClient();
@Module(
  global: true,
  bindings: [
    RpcProviderBinding.useFactory(provide: LlmClient, factory: createLlmClient),
  ],
  exports: [LlmClient],
)
final class LlmModule { const LlmModule(); }
''',
        additionalSources: {'lib/llm.dart': 'final class LlmClient {}\n'},
      );
      expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
      expect(run.compactOutput, isNot(contains('class LlmClient ')));
      expect(run.compactOutput, contains('class LlmClientRoot '));
    });

    test('avoids any imported or declared name, not only providers', () async {
      final run = await runModuleBuilder(
        '''
import 'package:dart_orpc/dart_orpc.dart';
import 'other.dart';
final class PaymentsClientRoot {}
@Module()
final class PaymentsModule { const PaymentsModule(); }
''',
        additionalSources: {
          'lib/other.dart': 'final class PaymentsClient {}\n',
        },
      );
      expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
      expect(run.compactOutput, contains('class PaymentsClientRoot2 '));
    });
  });
}
