@TestOn('vm')
@Timeout(Duration(minutes: 3))
library;

import 'dart:io';

import 'package:test/test.dart';

void main() {
  test('Given a program that uses only dart_orpc_contract '
      'When it is compiled to JavaScript '
      'Then dart2js accepts it', () async {
    final output = await Directory.systemTemp.createTemp('dart_orpc_js_');
    addTearDown(() => output.delete(recursive: true));

    final result = await Process.run(Platform.resolvedExecutable, [
      'compile',
      'js',
      '--output=${output.path}/main.js',
      'test/web_entry/main.dart',
    ]);

    expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
  });
}
