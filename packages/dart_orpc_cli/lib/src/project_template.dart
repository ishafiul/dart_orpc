import 'project_template_files.dart';

/// The app `dart_orpc create` writes. Its source is `template/`, a real app
/// named [_templateName], embedded by `tool/embed_template.dart`.
final class ProjectTemplate {
  const ProjectTemplate({required this.packageName});

  static const _templateName = 'orpc_starter';

  final String packageName;

  /// File contents by path relative to the project, with `/` separators.
  Map<String, String> get files => {
    for (final MapEntry(:key, :value) in projectTemplateFiles.entries)
      _rename(key): key.endsWith('.dart')
          ? _sortPackageImports(_rename(value))
          : _rename(value),
  };

  String _rename(String text) => text.replaceAll(_templateName, packageName);

  /// The lint rules want imports in order, and the new name can change it.
  String _sortPackageImports(String source) => source.replaceFirstMapped(
    RegExp("(?:^import 'package:.*;\n)+", multiLine: true),
    (block) =>
        ((block[0]!.trimRight().split('\n')..sort()).followedBy(['']))
            .join('\n'),
  );
}
