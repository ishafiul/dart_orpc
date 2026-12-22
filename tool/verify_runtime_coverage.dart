import 'dart:convert';
import 'dart:io';

const _minimumCoverage = '90';
const _runtimePackages = <String>[
  'dart_orpc_core',
  'dart_orpc_client',
  'dart_orpc_http',
  'dart_orpc_websocket',
  'dart_orpc_openapi',
];

/// How many times a suite that failed to load because the runner lost its
/// VM-service connection is run again.
const _vmServiceRetries = 2;

Future<void> main() async {
  for (final package in _runtimePackages) {
    final packagePath = 'packages/$package';
    final coverageDirectory = Directory('coverage/$package');
    if (coverageDirectory.existsSync()) {
      coverageDirectory.deleteSync(recursive: true);
    }

    // Run tests from the package itself: from the workspace root, `dart test`
    // does not bundle the native libraries of packages such as rust_http.
    await _test(packagePath, coverageDirectory);
    await _run([
      'run',
      'coverage:format_coverage',
      '--packages=.dart_tool/package_config.json',
      '--report-on=$packagePath/lib',
      '--in=${coverageDirectory.path}',
      '--out=coverage/$package.lcov',
      '--lcov',
    ]);
    await _run([
      'run',
      'tool/check_coverage.dart',
      'coverage/$package.lcov',
      _minimumCoverage,
      package,
    ]);
  }
}

/// Runs the package's tests with coverage.
///
/// With coverage on, the test runner connects to its own VM service over a
/// loopback WebSocket for every suite it loads. When the machine is busy
/// opening and closing loopback connections, that handshake sometimes fails
/// and the suite fails to load with "Connection closed before full header
/// was received" or "Connection reset by peer", naming the `/ws` URI. No test
/// ran, so nothing is wrong with the code under test. It happens with or
/// without rust_http, in packages that open no sockets at all (TEST-001).
///
/// When those load failures are the only failures, run just those suites
/// again into the same coverage directory: each suite writes its own coverage
/// file, so the rerun fills in what the failed load left out.
Future<void> _test(String packagePath, Directory coverageDirectory) async {
  final coverage = '--coverage=${coverageDirectory.absolute.path}';
  var result = await _capture([
    'test',
    coverage,
  ], workingDirectory: packagePath);
  for (var retry = 1; result.exitCode != 0; retry++) {
    final suites = _vmServiceLoadFailures(result.output);
    if (suites == null || retry > _vmServiceRetries) {
      exit(result.exitCode);
    }
    stdout.writeln(
      '\nThe test runner lost its VM-service connection while loading '
      '${suites.join(', ')}; running ${suites.length == 1 ? 'it' : 'them'} '
      'again (retry $retry of $_vmServiceRetries).\n',
    );
    result = await _capture([
      'test',
      coverage,
      ...suites,
    ], workingDirectory: packagePath);
  }
}

final _loadFailure = RegExp(r'Failed to load "([^"]+)": (.*)$');
final _vmServiceUri = RegExp(
  r'uri = https?://(127\.0\.0\.1|\[::1\]|localhost)'
  r':\d+/\S*/ws\b',
);
final _failingTest = RegExp(r'^  (\S+): loading (\S+)\s*$');

/// The suites that failed to load because the VM-service connection dropped,
/// or null when anything else failed too.
List<String>? _vmServiceLoadFailures(String output) {
  final lines = const LineSplitter().convert(output);
  final dropped = <String>{};
  for (final line in lines) {
    final match = _loadFailure.firstMatch(line);
    if (match == null) {
      continue;
    }
    final message = match.group(2)!;
    final connection =
        message.contains('Connection closed before full header') ||
        message.contains('Connection reset by peer');
    if (!connection || !_vmServiceUri.hasMatch(message)) {
      return null;
    }
    dropped.add(match.group(1)!);
  }

  final summary = lines.indexWhere((line) => line.trim() == 'Failing tests:');
  if (dropped.isEmpty || summary < 0) {
    return null;
  }
  final failing = lines
      .skip(summary + 1)
      .takeWhile((line) => line.trim().isNotEmpty)
      .toList();
  if (failing.isEmpty) {
    return null;
  }
  for (final line in failing) {
    final match = _failingTest.firstMatch(line);
    if (match == null ||
        match.group(1) != match.group(2) ||
        !dropped.contains(match.group(1))) {
      return null;
    }
  }
  return dropped.toList()..sort();
}

/// Runs `dart` with [arguments], echoing its output while keeping a copy.
Future<({int exitCode, String output})> _capture(
  List<String> arguments, {
  String? workingDirectory,
}) async {
  final process = await Process.start(
    Platform.resolvedExecutable,
    arguments,
    workingDirectory: workingDirectory,
  );
  final output = StringBuffer();
  Future<void> forward(Stream<List<int>> from, IOSink to) =>
      from.transform(utf8.decoder).forEach((chunk) {
        output.write(chunk);
        to.write(chunk);
      });
  await Future.wait([
    forward(process.stdout, stdout),
    forward(process.stderr, stderr),
  ]);
  return (exitCode: await process.exitCode, output: output.toString());
}

Future<void> _run(List<String> arguments, {String? workingDirectory}) async {
  final process = await Process.start(
    Platform.resolvedExecutable,
    arguments,
    workingDirectory: workingDirectory,
    mode: ProcessStartMode.inheritStdio,
  );
  final result = await process.exitCode;
  if (result != 0) {
    exit(result);
  }
}
