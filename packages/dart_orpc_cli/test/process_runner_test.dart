import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dart_orpc_cli/src/process_runner.dart';
import 'package:test/test.dart';

void main() {
  test('output that is not valid UTF-8 is piped with replacements', () async {
    final process = _FakeProcess(
      stdout: Stream.value([0x63, 0x61, 0x66, 0xe9, 0x0a, 0x6f, 0x6b, 0x0a]),
      stderr: Stream.value([0xff, 0x0a]),
    );
    final out = _Sink();
    final err = _Sink();

    pipeProcessOutput(
      process,
      stdoutSink: out.sink,
      stderrSink: err.sink,
      label: 'app',
    );
    await pumpEventQueue();

    expect(await out.text(), '[app] caf\uFFFD\n[app] ok\n');
    expect(await err.text(), '[app] \uFFFD\n');
  });
}

final class _Sink {
  final _bytes = StreamController<List<int>>();
  late final sink = IOSink(_bytes);

  Future<String> text() async {
    final text = utf8.decodeStream(_bytes.stream);
    await sink.close();
    return text;
  }
}

final class _FakeProcess implements Process {
  _FakeProcess({required this.stdout, required this.stderr});

  @override
  final Stream<List<int>> stdout;

  @override
  final Stream<List<int>> stderr;

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
