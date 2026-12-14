import 'package:build/build.dart';
import 'package:source_gen/source_gen.dart';

import 'analysis/rpc_error_declaration.dart';

/// Writes, for each class annotated with `@RpcError`, the mixin that
/// implements `RpcErrorDetails` and an extension on `RpcException` that
/// decodes the details on a client.
final class RpcErrorDetailsGenerator extends Generator {
  @override
  String generate(LibraryReader library, BuildStep buildStep) {
    final buffer = StringBuffer();
    for (final element in library.classes) {
      final declaration = readRpcErrorDeclaration(element);
      if (declaration != null) _writeDeclaration(buffer, declaration);
    }
    return buffer.toString();
  }

  void _writeDeclaration(StringBuffer buffer, RpcErrorDeclaration error) {
    final wireName = _stringLiteral(error.code.wireName);
    final className = error.className;
    buffer
      ..writeln('mixin ${error.mixinName} implements RpcErrorDetails {')
      ..writeln('  @override')
      ..writeln(
        '  RpcErrorCode get code => '
        'const RpcErrorCode($wireName, ${error.code.statusCode});',
      )
      ..writeln()
      ..writeln('  @override')
      ..writeln(
        '  String get defaultMessage => ${_stringLiteral(error.message)};',
      )
      ..writeln('}')
      ..writeln()
      ..writeln('extension ${error.extensionName} on RpcException {')
      ..writeln(
        '  /// The details of this `${error.code.wireName}` error, or `null` '
        'for',
      )
      ..writeln("  /// another error or for details that don't decode.")
      ..writeln('  $className? get ${error.getterName} {')
      ..writeln('    final details = this.details;')
      ..writeln(
        '    if (code.wireName != $wireName || details == null) return null;',
      )
      ..writeln('    try {')
      ..writeln('      return $className.fromJson(details);')
      ..writeln('    } on Object {')
      ..writeln('      return null;')
      ..writeln('    }')
      ..writeln('  }')
      ..writeln('}')
      ..writeln();
  }
}

/// [value] as a single-quoted Dart string literal.
String _stringLiteral(String value) {
  final escaped = value
      .replaceAll(r'\', r'\\')
      .replaceAll("'", r"\'")
      .replaceAll(r'$', r'\$')
      .replaceAll('\n', r'\n')
      .replaceAll('\r', r'\r');
  return "'$escaped'";
}
