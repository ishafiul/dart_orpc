import 'package:build/build.dart';
import 'package:dart_style/dart_style.dart';
import 'package:source_gen/source_gen.dart';

import 'contract_package/contract_package_options.dart';
import 'contract_package/dto_library_copy.dart';
import 'contract_package/package_files.dart';
import 'rpc_module_generator.dart';

/// Writes a browser-safe contract package into the `contract/` directory of
/// the server package: the server's DTO libraries, a typed client library per
/// module, a pubspec, and a library that exports them all.
///
/// Procedures stay declared once, on the server's controllers. The client
/// libraries are generated from the same resolved procedures as the
/// `.orpc.dart` libraries, and import nothing from the server except the
/// copied DTOs.
final class ContractPackageBuilder implements Builder {
  ContractPackageBuilder(this._options);

  final ContractPackageOptions? _options;

  @override
  Map<String, List<String>> get buildExtensions {
    final options = _options;
    if (options == null) {
      // Off: declare no outputs, so the builder never runs.
      return const {};
    }
    const directory = ContractPackageOptions.outputDirectory;
    return {
      'lib/{{}}.dart': [
        '$directory/lib/{{}}.dart',
        '$directory/lib/{{}}.client.dart',
      ],
      r'$package$': [
        '$directory/pubspec.yaml',
        '$directory/analysis_options.yaml',
        '$directory/lib/${options.packageName}.dart',
      ],
    };
  }

  @override
  Future<void> build(BuildStep buildStep) async {
    final options = _options;
    if (options == null) {
      return;
    }
    final input = buildStep.inputId;
    if (input.path == r'$package$') {
      await _writePackageFiles(buildStep, options);
      return;
    }

    if (options.isDtoLibrary(input.path)) {
      await buildStep.writeAsString(
        _output(input, options, ''),
        await copyDtoLibrary(buildStep, options),
      );
      return;
    }

    if (!await buildStep.resolver.isLibrary(input)) {
      await _copyDtoPart(buildStep, options);
      return;
    }

    if (!declaresRpcModule(await buildStep.inputLibrary)) {
      return;
    }
    final modules = await resolveContractModules(
      buildStep,
      AssetId(input.package, options.rootModule),
    );
    if (!modules.libraries.contains(input)) {
      return;
    }
    final library = await generateContractClientLibrary(
      buildStep,
      options: options,
      modules: modules,
    );
    await buildStep.writeAsString(
      _output(input, options, '.client'),
      _format(library, buildStep),
    );
  }

  /// Copies a part file, such as `todo_dtos.g.dart`, of a DTO library.
  Future<void> _copyDtoPart(
    BuildStep buildStep,
    ContractPackageOptions options,
  ) async {
    final input = buildStep.inputId;
    final content = await buildStep.readAsString(input);
    final owner = partOwner(content, input);
    if (owner == null ||
        owner.package != input.package ||
        !options.isDtoLibrary(owner.path)) {
      return;
    }
    await buildStep.writeAsString(
      _output(input, options, ''),
      copiedFileHeader(input) +
          rewriteDirectives(content, input: input, options: options),
    );
  }

  Future<void> _writePackageFiles(
    BuildStep buildStep,
    ContractPackageOptions options,
  ) async {
    final package = buildStep.inputId.package;
    const directory = ContractPackageOptions.outputDirectory;
    final dtoLibraries = await findDtoLibraries(buildStep, options);
    final modules = await resolveContractModules(
      buildStep,
      AssetId(package, options.rootModule),
    );

    await buildStep.writeAsString(
      AssetId(package, '$directory/pubspec.yaml'),
      await generatePubspec(buildStep, options, dtoLibraries: dtoLibraries),
    );
    await buildStep.writeAsString(
      AssetId(package, '$directory/analysis_options.yaml'),
      generatedAnalysisOptions,
    );
    await buildStep.writeAsString(
      AssetId(package, '$directory/lib/${options.packageName}.dart'),
      generateBarrel(
        options,
        dtoLibraries: dtoLibraries,
        moduleLibraries: modules.libraries,
      ),
    );
  }

  static AssetId _output(
    AssetId input,
    ContractPackageOptions options,
    String suffix,
  ) {
    final path = input.path;
    final stem = path.substring(0, path.length - '.dart'.length);
    return AssetId(input.package, options.outputPathFor('$stem$suffix.dart'));
  }

  static String _format(String source, BuildStep buildStep) {
    try {
      return DartFormatter(languageVersion: DartFormatter.latestLanguageVersion)
          .format(source);
    } on FormatterException catch (error) {
      throw InvalidGenerationSourceError(
        'dart_orpc_contract generated invalid Dart for '
        '${buildStep.inputId.uri}:\n${error.message()}\n\n$source',
      );
    }
  }
}
