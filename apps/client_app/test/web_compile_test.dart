@TestOn('vm')
@Timeout(Duration(minutes: 3))
library;

import 'dart:io';

import 'package:test/test.dart';

void main() {
  test('Given a browser program that imports only basic_app_contract '
      'When it is compiled to JavaScript '
      'Then dart2js accepts it', () async {
    final output = await Directory.systemTemp.createTemp('client_app_js_');
    addTearDown(() => output.delete(recursive: true));

    final result = await Process.run(Platform.resolvedExecutable, [
      'compile',
      'js',
      '--output=${output.path}/main.js',
      'web/main.dart',
    ]);

    expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
    expect(File('${output.path}/main.js').existsSync(), isTrue);
  });
}
