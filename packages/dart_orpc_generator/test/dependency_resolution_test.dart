import 'package:test/test.dart';

import 'support/generator_test_harness.dart';

void main() {
  group('Generated dependency ordering compatibility', () {
    test(
      'newly ready providers retain optional injection and disposal order',
      () async {
        final run = await runModuleBuilder(
          _source('First, Second, Consumer, Gap'),
        );
        expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
        final output = run.compactOutput;
        // The scope disposes in reverse build order, so building in this
        // order also fixes the disposal order.
        final positions = [
          builtProvider('first', 'First()'),
          builtProvider('second', 'Second(first)'),
          builtProvider('consumer', 'Consumer(second: second)'),
          builtProvider('gap', 'Gap()'),
        ].map(output.indexOf).toList();
        expect(positions, everyElement(isNonNegative));
        expect(positions, orderedEquals([...positions]..sort()));
      },
    );

    test(
      'optional dependencies the module lists later are built first',
      () async {
        final run = await runModuleBuilder(
          _source('Consumer, Second, First, Gap'),
        );
        expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
        final output = run.compactOutput;
        expect(
          output,
          contains(builtProvider('consumer', 'Consumer(second: second)')),
        );
        expect(output, contains(builtProvider('second', 'Second(first)')));
        expect(output, contains(builtProvider('gap', 'Gap()')));
      },
    );

    test('optional cycles do not prevent provider construction', () async {
      final run = await runModuleBuilder('''
import 'package:dart_orpc/dart_orpc.dart';
final class First { First({Second? second}); }
final class Second { Second({First? first}); }
@Module(providers: [First, Second])
final class AppModule { const AppModule(); }
''');
      expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
      expect(run.compactOutput, contains(builtProvider('first', 'First()')));
      expect(
        run.compactOutput,
        contains(builtProvider('second', 'Second(first: first)')),
      );
    });
  });
}

String _source(String providers) =>
    '''
import 'package:dart_orpc/dart_orpc.dart';
final class First {}
final class Second { Second(First first); }
final class Consumer { Consumer({Second? second}); }
final class Missing {}
final class Gap { Gap([Missing? missing, First? first]); }
@Module(providers: [$providers])
final class AppModule { const AppModule(); }
''';
