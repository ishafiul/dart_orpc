import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:build/build.dart';
import 'package:source_gen/source_gen.dart';

import 'browser_safety.dart';
import 'contract_package_options.dart';

const _serverFacadeUri = 'package:dart_orpc/dart_orpc.dart';
const _contractFacadeUri = 'package:dart_orpc_contract/dart_orpc_contract.dart';

/// Packages that only a server can use. A DTO that uses one of their symbols
/// cannot be copied into a browser-safe package.
const _serverOnlyPackages = {
  'dart_orpc',
  'dart_orpc_http',
  'dart_orpc_logger',
  'dart_orpc_openapi',
  'dart_orpc_websocket',
  'rust_http',
};

/// Header written above every copied file.
String copiedFileHeader(AssetId source) =>
    '// GENERATED CODE - DO NOT MODIFY BY HAND\n'
    '// Copied from ${source.uri} by dart_orpc_generator. Edit the original.\n\n';

/// Checks the DTO library [buildStep] is building and returns its copy for the
/// contract package.
///
/// The copy differs from the original only in its directives:
/// `package:dart_orpc/dart_orpc.dart` becomes `package:dart_orpc_contract`,
/// and URIs into the server package point into the contract package.
Future<String> copyDtoLibrary(
  BuildStep buildStep,
  ContractPackageOptions options,
) async {
  final input = buildStep.inputId;
  final rootPackage = input.package;

  final unsafe = await findBrowserUnsafeImport(
    buildStep,
    input,
    rootPackage: rootPackage,
    isAllowedRootLibrary: options.isDtoLibrary,
  );
  if (unsafe != null) {
    throw InvalidGenerationSourceError(
      'The DTO library ${input.uri} cannot be part of the contract package '
      '"${options.packageName}" because it reaches code that cannot run in a '
      'browser:\n  ${unsafe.describe()}\n'
      'DTO libraries (${options.dtoFiles.pattern}) may import only other DTO '
      'libraries, package:dart_orpc_contract or package:dart_orpc, and '
      'browser-safe packages.',
    );
  }

  final library = await buildStep.inputLibrary;
  await _rejectServerOnlySymbols(buildStep, library);

  final content = await buildStep.readAsString(input);
  return copiedFileHeader(input) +
      rewriteDirectives(content, input: input, options: options);
}

/// Returns [content] with its import, export and part-of URIs pointing into
/// the contract package.
String rewriteDirectives(
  String content, {
  required AssetId input,
  required ContractPackageOptions options,
}) {
  final unit = parseString(
    content: content,
    path: input.path,
    throwIfDiagnostics: false,
  ).unit;
  final literals = <StringLiteral>[
    for (final directive in unit.directives)
      ...switch (directive) {
        NamespaceDirective() => [
          directive.uri,
          for (final configuration in directive.configurations)
            configuration.uri,
        ],
        PartOfDirective(:final uri?) => [uri],
        _ => const <StringLiteral>[],
      },
  ];

  final buffer = StringBuffer();
  var offset = 0;
  for (final literal in literals) {
    final uri = literal.stringValue;
    final replacement = uri == null
        ? null
        : _contractUriFor(uri, input: input, options: options);
    if (replacement == null) {
      continue;
    }
    buffer
      ..write(content.substring(offset, literal.offset))
      ..write("'$replacement'");
    offset = literal.end;
  }
  buffer.write(content.substring(offset));
  return buffer.toString();
}

String? _contractUriFor(
  String uri, {
  required AssetId input,
  required ContractPackageOptions options,
}) {
  if (uri == _serverFacadeUri) {
    return _contractFacadeUri;
  }
  final prefix = 'package:${input.package}/';
  if (uri.startsWith(prefix)) {
    return options.contractUriFor('lib/${uri.substring(prefix.length)}');
  }
  return null;
}

/// Rejects DTO code that uses a symbol from a server-only package, which
/// `package:dart_orpc/dart_orpc.dart` exports but the contract facade does
/// not.
Future<void> _rejectServerOnlySymbols(
  BuildStep buildStep,
  LibraryElement library,
) async {
  final visitor = _ServerSymbolVisitor();
  for (final fragment in library.fragments) {
    final unit = await buildStep.resolver.astNodeFor(fragment, resolve: true);
    unit?.accept(visitor);
    final found = visitor.found;
    if (found != null) {
      throw InvalidGenerationSourceError(
        'The DTO library ${library.uri} uses "${found.displayName}" from '
        '${found.library?.uri}, which only a server can use. DTOs are copied '
        'into the browser-safe contract package, so they may use only what '
        'package:dart_orpc_contract exports.',
        element: found,
      );
    }
  }
}

final class _ServerSymbolVisitor extends RecursiveAstVisitor<void> {
  Element? found;

  void _check(Element? element) {
    if (found != null || element == null) {
      return;
    }
    final uri = element.library?.uri;
    if (uri != null &&
        uri.isScheme('package') &&
        _serverOnlyPackages.contains(uri.pathSegments.first)) {
      found = element;
    }
  }

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    _check(node.element);
    super.visitSimpleIdentifier(node);
  }

  @override
  void visitNamedType(NamedType node) {
    _check(node.element);
    super.visitNamedType(node);
  }
}

/// The library that the part file [content] belongs to, or `null` when
/// [content] is not a part file.
AssetId? partOwner(String content, AssetId part) {
  final unit = parseString(
    content: content,
    path: part.path,
    throwIfDiagnostics: false,
  ).unit;
  for (final directive in unit.directives) {
    if (directive is PartOfDirective) {
      final uri = directive.uri?.stringValue;
      if (uri == null) {
        return null;
      }
      return AssetId.resolve(Uri.parse(uri), from: part);
    }
  }
  return null;
}
