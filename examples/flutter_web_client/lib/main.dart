import 'package:basic_app_contract/basic_app_contract.dart';
import 'package:flutter/widgets.dart';

/// Base URL of the basic_app server. Override it with
/// `--dart-define=API_URL=https://example.com`.
const apiUrl = String.fromEnvironment(
  'API_URL',
  defaultValue: 'http://127.0.0.1:3000',
);

void main() => runApp(const TodoApp());

class TodoApp extends StatelessWidget {
  const TodoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: Color(0xFFFFFFFF),
        child: DefaultTextStyle(
          style: TextStyle(color: Color(0xFF1F2328), fontSize: 16),
          child: Padding(padding: EdgeInsets.all(24), child: TodoList()),
        ),
      ),
    );
  }
}

class TodoList extends StatefulWidget {
  const TodoList({super.key});

  @override
  State<TodoList> createState() => _TodoListState();
}

class _TodoListState extends State<TodoList> {
  late final Future<TodoListResponseDto> _todos = _loadTodos();

  /// Logs in as the demo user that `apps/client_app` creates, then lists
  /// todos through the generated client.
  Future<TodoListResponseDto> _loadTodos() async {
    final auth = AppClient(
      transports: RpcClientTransports.unary(HttpRpcTransport(baseUrl: apiUrl)),
    ).auth;
    final session = await auth.login(
      const LoginDto(email: 'client-app@example.com', password: 'client-app-1'),
    );
    final client = AppClient(
      transports: RpcClientTransports.unary(
        HttpRpcTransport(
          baseUrl: apiUrl,
          interceptors: const [RpcRetryInterceptor()],
          bearerTokenProvider: () => session.accessToken,
        ),
      ),
    );
    return client.todo.list();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<TodoListResponseDto>(
      future: _todos,
      builder: (context, snapshot) {
        if (snapshot.error case final RpcException error) {
          return Text('${error.code.wireName}: ${error.message}');
        }
        if (snapshot.error case final Object error) {
          return Text('$error');
        }
        final todos = snapshot.data;
        if (todos == null) {
          return const Text('Loading todos…');
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final todo in todos.items)
              Text('${todo.completed ? '[x]' : '[ ]'} ${todo.title}'),
          ],
        );
      },
    );
  }
}
