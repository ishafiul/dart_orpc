part of '../../rpc_module_generator.dart';

/// Finds the public library to import a type through when another package
/// declares it under its private `lib/src/`.
///
/// It is the library the app itself imported the type through: the first
/// import of [origins] that exposes it. Generated code then depends on the
/// same library as the app's own code, not on the other package's layout.
final class _PublicLibraries {
  _PublicLibraries({
    required this.currentPackage,
    required Iterable<LibraryElement> origins,
  }) : _candidates = {
         for (final origin in origins)
           for (final fragment in origin.fragments)
             for (final import in fragment.libraryImports)
               if (import.importedLibrary case final library?
                   when _isPublic(library, currentPackage))
                 library,
       };

  /// The libraries of [rootModule], the modules it imports, and their
  /// controllers and providers, the root module's first.
  factory _PublicLibraries.of(
    _ResolvedModule rootModule, {
    required String currentPackage,
  }) {
    final modules = [rootModule, ...rootModule.allImportedModules];
    return _PublicLibraries(
      currentPackage: currentPackage,
      origins: {
        for (final module in modules) module.moduleElement.library,
        for (final module in modules) ...[
          for (final controller in module.controllerBindings)
            controller.controllerElement.library,
          for (final instantiation in module.providerInstantiations)
            ?instantiation.providerElement.library,
        ],
      },
    );
  }

  final String currentPackage;
  final Set<LibraryElement> _candidates;

  /// The URI of the public library that exposes [element], with the names
  /// to `show` from it; `null` when [element]'s own library is not private,
  /// or no import exposes what is needed.
  ///
  /// The `show` keeps the public library's other names from clashing with
  /// those generated code uses. It lists the names of [element]'s library
  /// that [usedIn], the generated code that needs the import, mentions; or
  /// all of them when it is null, as for a DTO, whose generated helpers and
  /// enums sit next to it.
  ({String uri, List<String> names})? find(Element element, {String? usedIn}) {
    final library = element.library;
    if (library == null || !_isPrivate(library, currentPackage)) return null;
    final used = usedIn == null
        ? null
        : {for (final match in _identifier.allMatches(usedIn)) match[0]!};
    final needed = {
      for (final MapEntry(:key, :value)
          in library.exportNamespace.definedNames2.entries)
        if (used == null || used.contains(key)) key: value,
      ?_topLevelNameOf(element): _topLevelOf(element),
    };
    for (final candidate in _candidates) {
      final exposed = candidate.exportNamespace;
      if (needed.entries.every(
        (entry) => exposed.get2(entry.key) == entry.value,
      )) {
        return (
          uri: candidate.uri.toString(),
          names: needed.keys.toList()..sort(),
        );
      }
    }
    return null;
  }

  static final _identifier = RegExp(r'[A-Za-z_$][A-Za-z0-9_$]*');

  static bool _isPrivate(LibraryElement library, String currentPackage) {
    final uri = library.uri;
    return uri.scheme == 'package' &&
        uri.pathSegments.first != currentPackage &&
        uri.pathSegments.length > 1 &&
        uri.pathSegments[1] == 'src';
  }

  /// Generated `.orpc.dart` libraries are left out: whether one exists yet
  /// depends on the build order.
  static bool _isPublic(LibraryElement library, String currentPackage) =>
      library.uri.scheme == 'package' &&
      !library.uri.path.endsWith('.orpc.dart') &&
      !_isPrivate(library, currentPackage);
}

/// The top-level declaration [element] is or belongs to, such as the class of
/// a static factory method.
Element _topLevelOf(Element element) => switch (element.enclosingElement) {
  null || LibraryElement() => element,
  final enclosing => _topLevelOf(enclosing),
};

String? _topLevelNameOf(Element element) => _topLevelOf(element).name;
