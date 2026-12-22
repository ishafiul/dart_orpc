import 'dart:io';

import 'package:dart_orpc_cli/src/project_template.dart';
import 'package:test/test.dart';

import '../tool/embed_template.dart';

void main() {
  test('Given the template folder When it is embedded '
      'Then the committed copy is up to date', () {
    expect(
      File(embeddedTemplatePath).readAsStringSync(),
      embedTemplate(Directory('template')),
      reason: 'Run `dart run tool/embed_template.dart`.',
    );
  });

  group('Given a package name', () {
    test('When the template is rendered Then no template name is left', () {
      final files = const ProjectTemplate(packageName: 'my_app').files;

      expect(files, contains('lib/my_app.dart'));
      expect(
        {...files.keys, ...files.values}.join('\n'),
        isNot(contains('orpc_starter')),
      );
    });

    for (final name in ['aaa', 'zebra']) {
      test('When $name is rendered Then package imports stay sorted', () {
        final files = ProjectTemplate(packageName: name).files;

        for (final MapEntry(:key, :value) in files.entries) {
          if (!key.endsWith('.dart')) continue;
          final imports = [
            for (final line in value.split('\n'))
              if (line.startsWith('import ')) line,
          ];
          expect(imports, [...imports]..sort(), reason: key);
        }
      });
    }
  });

  group('Given a rendered app', () {
    final files = const ProjectTemplate(packageName: 'my_app').files;

    test('Then both lint plugins are on', () {
      expect(
        files['analysis_options.yaml'],
        allOf(
          contains('include: package:dart_orpc_lints/app.yaml'),
          contains('\n  strict_dart_lints:'),
          contains('\n  dart_orpc_lints:'),
        ),
      );
      expect(files['pubspec.yaml'], contains('  dart_orpc_lints: ^'));
    });

    test('Then its CI fails on any lint issue', () {
      expect(
        files['.github/workflows/ci.yml'],
        contains('dart analyze --fatal-infos'),
      );
    });

    test('Then git ignores secrets and generated code, not the lockfile', () {
      final ignored = files['.gitignore']!.split('\n');

      expect(
        ignored,
        containsAll(['.env', '.dart_tool/', '*.g.dart', '*.orpc.dart']),
      );
      expect(ignored, isNot(contains('pubspec.lock')));
    });
  });
}
