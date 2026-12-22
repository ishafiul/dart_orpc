import 'dart:io';

import 'package:args/args.dart';
import 'package:path/path.dart' as path;

import '../command.dart';
import '../process_runner.dart';
import '../project_template.dart';

const _dartKeywords = {
  'assert', 'await', 'break', 'case', 'catch', 'class', 'const', 'continue',
  'default', 'do', 'else', 'enum', 'extends', 'false', 'final', 'finally',
  'for', 'if', 'in', 'is', 'new', 'null', 'rethrow', 'return', 'super',
  'switch', 'this', 'throw', 'true', 'try', 'var', 'void', 'while', 'with',
  'yield', //
};

/// What turns the written files into an app that runs, in order.
const _setUpSteps = [
  // Raises the template's constraints to the newest versions, majors too.
  _SetUpStep('Getting the latest dependencies', 'pub', [
    'pub',
    'upgrade',
    '--major-versions',
    '--tighten',
  ]),
  _SetUpStep('Generating code', 'build', ['run', 'build_runner', 'build']),
  _SetUpStep('Linting', 'lint', ['analyze', '--fatal-infos']),
];

final class _SetUpStep {
  const _SetUpStep(this.title, this.label, this.arguments);

  final String title;
  final String label;
  final List<String> arguments;

  @override
  String toString() => 'dart ${arguments.join(' ')}';
}

final class CreateCommand implements DartOrpcCommand {
  CreateCommand({
    required Directory currentDirectory,
    required IOSink stdoutSink,
    required IOSink stderrSink,
    required ProcessStarter processStarter,
  }) : _currentDirectory = currentDirectory,
       _stdout = stdoutSink,
       _stderr = stderrSink,
       _processStarter = processStarter;

  final Directory _currentDirectory;
  final IOSink _stdout;
  final IOSink _stderr;
  final ProcessStarter _processStarter;

  @override
  String get name => 'create';

  @override
  String get description =>
      'Create a dart_orpc app that is ready to run, lint and test.';

  @override
  ArgParser buildParser() {
    return ArgParser()
      ..addFlag(
        'help',
        abbr: 'h',
        negatable: false,
        help: 'Show usage information for create.',
      )
      ..addFlag(
        'pub-get',
        defaultsTo: true,
        help:
            'Get the latest dependencies, generate code and lint the new app. '
            'Turn it off to only write the files.',
      );
  }

  @override
  Future<int> run(ArgResults results) async {
    if (results.rest.length != 1) {
      _stderr.writeln('Provide exactly one project directory.');
      _stderr.writeln('Usage: dart_orpc create <project_directory>');
      return 64;
    }

    final projectPath = results.rest.single;
    final projectDirectory = Directory(
      path.normalize(path.join(_currentDirectory.path, projectPath)),
    );
    final packageName = path.basename(projectDirectory.path);
    if (!_isValidPackageName(packageName)) {
      _stderr.writeln(
        'Invalid Dart package name "$packageName". '
        'Use lowercase letters, numbers, and underscores.',
      );
      return 64;
    }

    if (!_isAvailablePackageName(packageName)) {
      _stderr.writeln(
        'Cannot name the app "$packageName": it is a Dart keyword or a package '
        'the app depends on.',
      );
      return 64;
    }

    if (await projectDirectory.exists() &&
        !await projectDirectory.list().isEmpty) {
      _stderr.writeln(
        'Cannot create "$projectPath": the destination is not empty.',
      );
      return 73;
    }

    await projectDirectory.create(recursive: true);
    final template = ProjectTemplate(packageName: packageName);
    for (final entry in template.files.entries) {
      final file = File(path.join(projectDirectory.path, entry.key));
      await file.parent.create(recursive: true);
      await file.writeAsString(entry.value);
    }

    _stdout.writeln('Created $packageName at ${projectDirectory.path}.');

    final setUp = results['pub-get'] as bool;
    if (setUp) {
      for (final step in _setUpSteps) {
        _stdout.writeln('');
        _stdout.writeln('${step.title}...');
        final exitCode = await _run(step, projectDirectory);
        if (exitCode != 0) {
          _stderr.writeln('');
          _stderr.writeln(
            '${step.title} failed. The files are in ${projectDirectory.path}; '
            'fix the problem above, then run there:',
          );
          for (final left in _setUpSteps.skip(_setUpSteps.indexOf(step))) {
            _stderr.writeln('  $left');
          }
          return exitCode;
        }
      }
    }

    _stdout.writeln('');
    _stdout.writeln(
      setUp ? '$packageName is ready. Next steps:' : 'Next steps:',
    );
    _stdout.writeln('  cd $projectPath');
    if (!setUp) {
      for (final step in _setUpSteps) {
        _stdout.writeln('  $step');
      }
    }
    _stdout.writeln('  dart run bin/server.dart');
    _stdout.writeln('');
    _stdout.writeln('Then open http://127.0.0.1:3000.');
    return 0;
  }

  Future<int> _run(_SetUpStep step, Directory project) async {
    final process = await _processStarter(
      'dart',
      step.arguments,
      workingDirectory: project.path,
    );
    pipeProcessOutput(
      process,
      stdoutSink: _stdout,
      stderrSink: _stderr,
      label: step.label,
    );
    return process.exitCode;
  }

  /// A package can't share its name with a Dart keyword or with one of its own
  /// dependencies.
  bool _isAvailablePackageName(String name) =>
      !_dartKeywords.contains(name) &&
      !RegExp(
        '^  $name:',
        multiLine: true,
      ).hasMatch(ProjectTemplate(packageName: '-').files['pubspec.yaml']!);

  bool _isValidPackageName(String name) {
    return RegExp(r'^[a-z][a-z0-9_]*$').hasMatch(name);
  }
}
