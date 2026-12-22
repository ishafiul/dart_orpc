import 'package:build/build.dart';

import 'rpc_module_generator.dart';
import 'typescript/typescript_client_options.dart';

/// Writes a TypeScript client for a server package's procedures.
///
/// It is generated from the same resolved procedures and DTO schemas as the
/// Dart clients and OpenAPI, and depends on nothing but `fetch`.
final class TypeScriptClientBuilder implements Builder {
  const TypeScriptClientBuilder(this._options);

  final TypeScriptClientOptions? _options;

  @override
  Map<String, List<String>> get buildExtensions => switch (_options) {
    // Off: declare no outputs, so the builder never runs.
    null => const {},
    final options => {
      r'$package$': [options.output],
    },
  };

  @override
  Future<void> build(BuildStep buildStep) async {
    final options = _options;
    if (options == null) return;
    final package = buildStep.inputId.package;
    await buildStep.writeAsString(
      AssetId(package, options.output),
      await generateTypeScriptClient(
        buildStep,
        AssetId(package, options.rootModule),
      ),
    );
  }
}
