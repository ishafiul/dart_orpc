/// Whether [path] is a plain path inside the server package, where a builder
/// may write: relative, with `/` separators, and without `.`, `..` or hidden
/// directories.
bool isClientOutputPath(String path) =>
    !path.contains(r'\') &&
    !path.split('/').any((part) => part.isEmpty || part.startsWith('.'));
