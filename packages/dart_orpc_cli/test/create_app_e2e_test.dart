@Tags(['e2e'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:dart_orpc_cli/dart_orpc_cli.dart';
import 'package:path/path.dart' as path;
import 'package:test/test.dart';

void main() {
  late Directory sandbox;
  late Directory app;

  setUpAll(() async {
    sandbox = await Directory.systemTemp.createTemp('dart_orpc_create_e2e_');
    app = Directory(path.join(sandbox.path, 'created_app'));
  });
  tearDownAll(() => sandbox.delete(recursive: true));

  test('Given the published packages When an app is created '
      'Then it is linted, passes its own checks and serves', () async {
    final exitCode = await DartOrpcCli(currentDirectory: sandbox)
        .run(['create', 'created_app']);

    expect(exitCode, 0);
    await _expectOwnChecksPass(app);
    await _expectServes(app);
  });

  test('Given a created app When its code breaks a dart_orpc rule and a base '
      'rule Then its lint fails', () async {
    final service = File(
      path.join(app.path, 'lib', 'src', 'hello', 'hello_service.dart'),
    );
    final original = service.readAsStringSync();
    addTearDown(() => service.writeAsStringSync(original));
    service.writeAsStringSync(
      '$original\n// A comment.\nvoid fail() => throw const FormatException();\n',
    );

    final lint = await _dart(app, ['analyze', '--fatal-infos']);

    expect(lint.exitCode, isNot(0));
    expect(lint.stdout, contains('no_code_comments'));
    expect(lint.stdout, contains('throw_framework_errors'));
  });

  test('Given the packages of this checkout When the created app uses them '
      'Then it still builds, passes its checks and serves', () async {
    final packages = Directory(path.absolute('..'));
    final overrides = StringBuffer('dependency_overrides:\n');
    for (final package in packages.listSync().whereType<Directory>()) {
      if (!File(path.join(package.path, 'pubspec.yaml')).existsSync()) continue;
      overrides
        ..writeln('  ${path.basename(package.path)}:')
        ..writeln('    path: ${jsonEncode(package.path)}');
    }
    File(path.join(app.path, 'pubspec_overrides.yaml'))
        .writeAsStringSync('$overrides');

    await _expectSucceeds(app, ['pub', 'get']);
    await _expectOwnChecksPass(app);
    await _expectServes(app);
  });
}

/// The steps of the app's own CI workflow.
Future<void> _expectOwnChecksPass(Directory app) async {
  await _expectSucceeds(app, [
    'format',
    '--output=none',
    '--set-exit-if-changed',
    '.',
  ]);
  await _expectSucceeds(app, ['run', 'build_runner', 'build']);
  await _expectSucceeds(app, ['analyze', '--fatal-infos']);
  await _expectSucceeds(app, ['test']);
}

Future<void> _expectServes(Directory app) async {
  final port = await _freePort();
  final server = await Process.start(
    Platform.resolvedExecutable,
    ['run', 'bin/server.dart'],
    workingDirectory: app.path,
    environment: {'PORT': '$port'},
  );
  final output = StringBuffer();
  server.stdout.transform(utf8.decoder).listen(output.write);
  server.stderr.transform(utf8.decoder).listen(output.write);
  final client = HttpClient();
  Future<(int, String)> get(String path) async {
    final request = await client.get('127.0.0.1', port, path);
    final response = await request.close();
    return (response.statusCode, await utf8.decodeStream(response));
  }

  try {
    await _waitForPort(port, output);
    final (pageStatus, page) = await get('/');
    expect(pageStatus, 200);
    expect(page, contains('created_app is running'));
    expect(await get('/hello/Dart'), (200, '{"message":"Hello, Dart!"}'));
    final (invalidStatus, invalid) = await get('/hello/D');
    expect(invalidStatus, 400);
    expect(invalid, contains('at least 2 characters'));
    expect((await get('/docs')).$1, 200);
  } finally {
    client.close(force: true);
    server.kill();
    await server.exitCode;
  }
}

Future<void> _waitForPort(int port, StringBuffer output) async {
  for (var attempt = 0; attempt < 240; attempt++) {
    try {
      (await Socket.connect('127.0.0.1', port)).destroy();
      return;
    } on SocketException {
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
  }
  fail('The server did not start:\n$output');
}

Future<int> _freePort() async {
  final socket = await ServerSocket.bind('127.0.0.1', 0);
  final port = socket.port;
  await socket.close();
  return port;
}

Future<void> _expectSucceeds(Directory app, List<String> arguments) async {
  final result = await _dart(app, arguments);
  expect(
    result.exitCode,
    0,
    reason: 'dart ${arguments.join(' ')}\n${result.stdout}\n${result.stderr}',
  );
}

Future<ProcessResult> _dart(Directory app, List<String> arguments) =>
    Process.run(
      Platform.resolvedExecutable,
      arguments,
      workingDirectory: app.path,
    );
