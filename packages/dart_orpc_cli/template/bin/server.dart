import 'package:dart_orpc/dart_orpc.dart';
import 'package:orpc_starter/orpc_starter.dart';

const _apiTitle = 'orpc_starter API';
const _publicFolder = 'public';
const _portVariable = 'PORT';
const _defaultPort = 3000;

Future<void> main() async {
  final env = EnvReader.load();
  final app = await const AppModule().buildRpcApp(
    openApi: const OpenApiDocumentOptions(title: _apiTitle),
    staticAssets: const RpcHttpStaticOptions(directory: _publicFolder),
    observer: RpcLogger(),
  );
  await app.listen(env.port(_portVariable, fallback: _defaultPort));
}
