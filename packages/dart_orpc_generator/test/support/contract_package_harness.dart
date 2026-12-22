import 'dart:io';
import 'dart:isolate';

import 'package:build/build.dart';
import 'package:build_test/build_test.dart';
import 'package:dart_orpc_generator/dart_orpc_generator.dart';

/// Options that turn the contract builder on for package `a`.
const contractOptions = <String, Object?>{
  'package_name': 'a_contract',
  'root_module': 'lib/app.dart',
};

/// Runs the `dart_orpc_contract` builder on [sources], keyed by path in
/// package `a` (for example `lib/app.dart`), plus [otherPackages], keyed by
/// full asset id (for example `b|lib/b.dart`).
Future<ContractBuilderRun> runContractBuilder(
  Map<String, String> sources, {
  Map<String, Object?> options = contractOptions,
  Map<String, String> otherPackages = const {},
}) async {
  final readerWriter = TestReaderWriter(rootPackage: 'a');
  await readerWriter.testing.loadIsolateSources();
  final result = await testBuilder(
    dartOrpcContractBuilder(BuilderOptions(options)),
    {
      'a|pubspec.yaml': _pubspec,
      // Real builds read it to pin dart_orpc_contract; the test loader only
      // provides lib/ files. A fixed version keeps the goldens stable across
      // releases.
      'dart_orpc_contract|pubspec.yaml':
          'name: dart_orpc_contract\nversion: 1.0.0\n',
      for (final entry in sources.entries) 'a|${entry.key}': entry.value,
      ...otherPackages,
    },
    rootPackage: 'a',
    readerWriter: readerWriter,
  );
  return ContractBuilderRun(readerWriter, result);
}

const _pubspec = '''
name: a
environment:
  sdk: ^3.14.0
dependencies:
  dart_orpc: ^0.1.0-dev.19
  meta: ^1.16.0
''';

final class ContractBuilderRun {
  const ContractBuilderRun(this._readerWriter, this.result);

  final TestReaderWriter _readerWriter;
  final TestBuilderResult result;

  bool get succeeded => result.succeeded;

  List<String> get errors => result.errors.toList();

  /// Paths of every file written, sorted.
  List<String> get outputs =>
      [for (final asset in result.outputs) asset.path]..sort();

  /// Paths of the files written under `contract/`, sorted.
  List<String> get contractFiles =>
      result.outputs
          .where((asset) => asset.path.startsWith('contract/'))
          .map((asset) => asset.path)
          .toList()
        ..sort();

  /// Reads an output; the test writer keeps outputs in the generated cache.
  String read(String path) => _readerWriter.testing.readString(
    AssetId('a', '.dart_tool/build/generated/a/$path'),
  );
}

/// Compares [actual] with the golden file [name] under
/// `test/goldens/contract_package/`. Set `UPDATE_GOLDENS=1` to rewrite it.
Future<void> expectGolden(String actual, String name) async {
  final file = File.fromUri(
    (await _packageRoot('dart_orpc_generator'))
        .resolve('test/goldens/contract_package/$name'),
  );
  if (Platform.environment['UPDATE_GOLDENS'] == '1') {
    file
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(actual);
    return;
  }
  if (!file.existsSync()) {
    throw StateError(
      'Missing golden ${file.path}. Run with UPDATE_GOLDENS=1 to create it.',
    );
  }
  final expected = file.readAsStringSync();
  if (actual != expected) {
    throw StateError(
      'Output differs from golden ${file.path}. Run with UPDATE_GOLDENS=1 '
      'to update it after checking the change.\n--- actual ---\n$actual',
    );
  }
}

/// The root directory of [package], wherever the tests run from.
Future<Uri> _packageRoot(String package) async {
  final library = await Isolate.resolvePackageUri(
    Uri.parse('package:$package/'),
  );
  if (library == null) {
    throw StateError('Cannot resolve package:$package.');
  }
  return library.resolve('../');
}
