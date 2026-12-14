// serve: the dart_orpc plaintext app on port 18098, on one isolate.
import 'dart:io';

import 'package:plaintext_dart_orpc_server/hello.orpc.dart';

Future<void> main() async {
  final app = await const HelloModule().buildRpcApp();
  await app.listen(18098, hostname: '127.0.0.1');
  stdout.writeln('ready dart_orpc');
  await ProcessSignal.sigterm.watch().first;
  exit(0);
}
