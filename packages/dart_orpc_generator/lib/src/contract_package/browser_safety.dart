import 'dart:collection';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:build/build.dart';

/// SDK libraries that dart2js and dartdevc do not provide.
const browserUnavailableSdkLibraries = {
  'dart:cli',
  'dart:ffi',
  'dart:io',
  'dart:isolate',
  'dart:mirrors',
  'dart:nativewrappers',
};

/// Packages whose libraries are compiled to JavaScript by their own tests, so
/// the walk does not enter them.
const browserSafeRuntimePackages = {
  'dart_orpc_annotations',
  'dart_orpc_client',
  'dart_orpc_contract',
  'dart_orpc_core',
  'dart_orpc_luthor',
};

/// `dart.library.*` conditions that hold when compiling for a browser.
const _browserLibraries = {
  'async',
  'collection',
  'convert',
  'core',
  'html',
  'indexed_db',
  'js',
  'js_interop',
  'js_interop_unsafe',
  'js_util',
  'math',
  'svg',
  'typed_data',
  'web_audio',
  'web_gl',
};

/// An import chain that ends in a library a browser cannot load.
final class BrowserUnsafeImport {
  const BrowserUnsafeImport(this.chain, this.reason);

  /// URIs from the starting library to the offending import, in order.
  final List<String> chain;

  /// Why the last URI in [chain] is not allowed.
  final String reason;

  String describe() => '${chain.join('\n  -> ')}\n  ($reason)';
}

/// Walks the imports and exports of [start] as a browser compiler sees them,
/// with conditional imports resolved for the web, and returns the first chain
/// that reaches a library a browser cannot load.
///
/// [rootPackage] is the server package. Its libraries may be imported only
/// when [isAllowedRootLibrary] accepts their path; those libraries are not
/// entered, because each is checked on its own. `package:dart_orpc/...` is
/// accepted only from the server package's DTO libraries, which the contract
/// builder rewrites to `package:dart_orpc_contract`.
Future<BrowserUnsafeImport?> findBrowserUnsafeImport(
  BuildStep buildStep,
  AssetId start, {
  required String rootPackage,
  required bool Function(String path) isAllowedRootLibrary,
}) async {
  final parents = <AssetId, AssetId?>{start: null};
  final queue = Queue<AssetId>()..add(start);

  List<String> chainTo(AssetId? last, String uri) {
    final chain = <String>[uri];
    for (var asset = last; asset != null; asset = parents[asset]) {
      chain.add(asset.uri.toString());
    }
    return chain.reversed.toList(growable: false);
  }

  while (queue.isNotEmpty) {
    final library = queue.removeFirst();
    if (!await buildStep.canRead(library)) {
      continue;
    }
    final unit = parseString(
      content: await buildStep.readAsString(library),
      path: library.path,
      throwIfDiagnostics: false,
    ).unit;

    for (final directive in unit.directives.whereType<NamespaceDirective>()) {
      final uriText = _browserUri(directive);
      if (uriText == null) {
        continue;
      }
      final uri = Uri.parse(uriText);
      if (uri.isScheme('dart')) {
        if (browserUnavailableSdkLibraries.contains(uriText)) {
          return BrowserUnsafeImport(
            chainTo(library, uriText),
            '$uriText is not available in browsers',
          );
        }
        continue;
      }

      final AssetId target;
      try {
        target = AssetId.resolve(uri, from: library);
      } on UnsupportedError {
        continue;
      }
      if (target.package == 'dart_orpc') {
        final fromRootDto =
            library.package == rootPackage &&
            isAllowedRootLibrary(library.path);
        if (fromRootDto && target.path == 'lib/dart_orpc.dart') {
          continue;
        }
        return BrowserUnsafeImport(
          chainTo(library, target.uri.toString()),
          'package:dart_orpc includes the HTTP server; import '
          'package:dart_orpc_contract/dart_orpc_contract.dart instead',
        );
      }
      if (browserSafeRuntimePackages.contains(target.package)) {
        continue;
      }
      if (target.package == rootPackage) {
        if (isAllowedRootLibrary(target.path)) {
          continue;
        }
        return BrowserUnsafeImport(
          chainTo(library, target.uri.toString()),
          'server code is not part of the contract; only DTO libraries may '
          'import each other',
        );
      }
      if (!parents.containsKey(target)) {
        parents[target] = library;
        queue.add(target);
      }
    }
  }
  return null;
}

/// The URI a browser compiler picks for [directive].
String? _browserUri(NamespaceDirective directive) {
  for (final configuration in directive.configurations) {
    if (_holdsInBrowser(configuration)) {
      return configuration.uri.stringValue;
    }
  }
  return directive.uri.stringValue;
}

bool _holdsInBrowser(Configuration configuration) {
  final name = configuration.name.tokens.map((token) => token.lexeme).join('.');
  final expected = configuration.value?.stringValue ?? 'true';
  if (!name.startsWith('dart.library.')) {
    return false;
  }
  final available = _browserLibraries.contains(
    name.substring('dart.library.'.length),
  );
  return expected == (available ? 'true' : 'false');
}
