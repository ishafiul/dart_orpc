import 'dart:io';

/// [path] with forward slashes on every platform.
String normalizePath(String path) {
  return path.replaceAll('\\', '/');
}

/// [path] as [normalizePath] returns it, without a trailing slash.
String normalizeDirectoryPath(String path) {
  final normalizedPath = normalizePath(path);
  if (normalizedPath == '/') {
    return normalizedPath;
  }

  return normalizedPath.endsWith('/')
      ? normalizedPath.substring(0, normalizedPath.length - 1)
      : normalizedPath;
}

/// The directory at [path], relative to [currentDirectory] unless absolute.
Directory resolveDirectory(Directory currentDirectory, String path) {
  final directory = Directory(path);
  if (directory.isAbsolute) {
    return directory.absolute;
  }

  return Directory.fromUri(currentDirectory.uri.resolve(path));
}

/// The file at [path], relative to [baseDirectory] unless absolute.
File resolveFile(Directory baseDirectory, String path) {
  final file = File(path);
  if (file.isAbsolute) {
    return file.absolute;
  }

  return File.fromUri(baseDirectory.uri.resolve(path));
}
