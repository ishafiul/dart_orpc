import 'package:dart_orpc/dart_orpc.dart';
import 'package:orpc_starter/src/hello/hello_controller.dart';
import 'package:orpc_starter/src/hello/hello_service.dart';

@Module(controllers: [HelloController], providers: [HelloService])
final class HelloModule {
  const HelloModule();
}
