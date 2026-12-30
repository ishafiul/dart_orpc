import 'dart:convert';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:test/test.dart';

const _metadata = ProcedureMetadata(
  rpcMethod: 'notes.read',
  controllerNamespace: 'notes',
  methodName: 'read',
  inputTypeCode: 'String',
  outputTypeCode: 'String',
);

/// Lets only the owner's note through.
final class _OwnerGuard implements RpcGuard {
  final List<Object?> seen = [];

  @override
  void canActivate(RpcGuardContext context) {
    final input = context.input;
    seen.add(input);
    if (input != 'mine') throw RpcException.forbidden('not yours');
  }
}

final class _BlindGuard implements RpcGuard {
  @override
  void canActivate(RpcGuardContext context) {}
}

void main() {
  late _OwnerGuard guard;
  late int decoded;

  setUp(() {
    guard = _OwnerGuard();
    decoded = 0;
  });

  String decode(RpcHttpRequest request, Map<String, String> pathParameters) {
    decoded++;
    final id = pathParameters['id']!;
    if (id == 'bad') throw RpcException.badRequest('bad id');
    return id;
  }

  Future<(int, String)> get(RegisteredRestRoute route, String path) async {
    final app = RpcHttpApp(
      procedures: RpcProcedureRegistry(const []),
      restRoutes: RestRouteRegistry([route]),
    );
    final response = await app.handler(
      RpcHttpRequest(method: 'GET', path: path),
    );
    final content = response.content;
    if (content is! RpcStreamingHttpBody) {
      final body = response.body;
      return (
        response.statusCode,
        body is List<int> ? utf8.decode(body) : '$body',
      );
    }
    return (response.statusCode, await utf8.decodeStream(content.chunks));
  }

  for (final (name, build) in <(String, RegisteredRestRoute Function())>[
    (
      'unary',
      () => RestUnaryRoute.withInput<String>(
        method: 'GET',
        path: '/notes/:id',
        decodeInput: decode,
        handler: (_, _, _, input) => 'note $input',
        metadata: _metadata,
        guards: [guard],
      ),
    ),
    (
      'SSE',
      () => RestStreamRoute.withInput<String>(
        path: '/notes/:id',
        decodeInput: decode,
        handler: (_, _, _, input) => Stream.value('note $input'),
        metadata: _metadata,
        guards: [guard],
      ),
    ),
  ]) {
    group('Given a $name route whose guard checks the input', () {
      test('When the guard refuses it Then the call is forbidden', () async {
        final (status, _) = await get(build(), '/notes/theirs');

        expect(status, 403);
        expect(guard.seen, ['theirs']);
      });

      test('When the guard accepts it Then the handler gets the same input, '
          'decoded once', () async {
        final (status, body) = await get(build(), '/notes/mine');

        expect(status, 200);
        expect(body, contains('note mine'));
        expect(decoded, 1);
      });

      test('When it does not decode Then the guard never runs', () async {
        final (status, _) = await get(build(), '/notes/bad');

        expect(status, 400);
        expect(guard.seen, isEmpty);
      });
    });
  }

  group('Given a route that cannot give the guards its input', () {
    RestUnaryRoute route(RpcGuard guard, {ProcedureMetadata? metadata}) =>
        RestUnaryRoute(
          method: 'GET',
          path: '/notes/:id',
          handler: (_, _, pathParameters) => 'note ${pathParameters['id']}',
          metadata: metadata ?? _metadata,
          guards: [guard],
        );

    test('When a guard reads it Then the call is refused', () async {
      final (status, body) = await get(route(guard), '/notes/mine');

      expect(status, 500);
      expect(body, isNot(contains('note mine')));
    });

    test('When no guard reads it Then the call goes on', () async {
      final (status, body) = await get(route(_BlindGuard()), '/notes/mine');

      expect(status, 200);
      expect(body, contains('note mine'));
    });

    test('When the procedure takes no input Then guards get null', () async {
      const metadata = ProcedureMetadata(
        rpcMethod: 'notes.list',
        controllerNamespace: 'notes',
        methodName: 'list',
        outputTypeCode: 'String',
      );

      final (status, _) = await get(
        route(guard, metadata: metadata),
        '/notes/mine',
      );

      expect(status, 403);
      expect(guard.seen, [null]);
    });
  });
}
