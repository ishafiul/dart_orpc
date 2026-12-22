import 'package:dart_orpc/dart_orpc.dart';
import 'package:orpc_starter/src/hello/hello_module.dart';

@Module(imports: [HelloModule])
final class AppModule {
  const AppModule();
}
