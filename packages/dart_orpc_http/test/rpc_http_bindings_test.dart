import 'dart:async';
import 'dart:convert';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:test/test.dart';

const _userKey = RpcContextKey<String>('test.user');
const _sourceKey = RpcContextKey<String>('test.source');
const _metadata = ProcedureMetadata(
  rpcMethod: 'user.me',
  controllerNamespace: 'user',
  methodName: 'me',
  outputTypeCode: 'JsonObject',
);

/// Typed values that guards and middleware attach reach the handler, over
/// REST and over `POST /rpc`.
void main() {
  /// The bindings a handler sees, as JSON.
  JsonObject seen(RpcContext context) => {
    'user': context.binding(_userKey),
    'source': context.binding(_sourceKey),
  };

  RpcHttpMiddleware bindUser(String user) =>
      (next) =>
          (request) => next(
            request.copyWith(
              bindings: request.bindings.withValue(_userKey, user),
            ),
          );

  Future<JsonObject> body(Future<RpcHttpResponse> response) async {
    final result = await response;
    expect(result.statusCode, 200, reason: '${result.body}');
    final value = result.body;
    return jsonDecode(value is List<int> ? utf8.decode(value) : '$value')
        as JsonObject;
  }

  RestRouteRegistry routes({List<RpcGuard> guards = const []}) =>
      RestRouteRegistry([
        RestUnaryRoute(
          method: 'GET',
          path: '/me',
          metadata: _metadata,
          guards: guards,
          handler: (context, _, _) => seen(context),
        ),
      ]);

  RpcProcedureRegistry procedures({List<RpcGuard> guards = const []}) =>
      RpcProcedureRegistry([
        RpcUnaryProcedure<Null, JsonObject>(
          method: 'user.me',
          metadata: _metadata,
          decodeInput: (_) => null,
          encodeOutput: (output) => output,
          guards: guards,
          handler: (context, _) => seen(context),
        ),
      ]);

  const restRequest = RpcHttpRequest(method: 'GET', path: '/me');
  final rpcRequest = RpcHttpRequest(
    method: 'POST',
    path: '/rpc',
    headers: const {'content-type': 'application/json'},
    body: jsonEncode({'method': 'user.me'}),
  );

  group('Given a guard that binds the user', () {
    final guard = _Guard((guard) => guard.bind(_userKey, 'from-guard'));

    test('When a REST route runs Then its handler sees the user', () async {
      final handler = createRpcHttpHandler(
        procedures: procedures(),
        restRoutes: routes(guards: [guard]),
      );

      expect(await body(handler(restRequest)), {
        'user': 'from-guard',
        'source': null,
      });
    });

    test('When an RPC procedure runs Then its handler sees the user', () async {
      final handler = createRpcHttpHandler(
        procedures: procedures(guards: [guard]),
      );

      expect((await body(handler(rpcRequest)))['data'], {
        'user': 'from-guard',
        'source': null,
      });
    });
  });

  group('Given middleware that binds the user', () {
    test(
      'When a REST route runs Then its guard and handler see the user',
      () async {
        String? seenByGuard;
        final handler = createRpcHttpHandler(
          procedures: procedures(),
          restRoutes: routes(
            guards: [
              _Guard((guard) {
                seenByGuard = guard.rpcContext.binding(_userKey);
              }),
            ],
          ),
          middleware: [bindUser('from-middleware')],
        );

        expect(await body(handler(restRequest)), {
          'user': 'from-middleware',
          'source': null,
        });
        expect(seenByGuard, 'from-middleware');
      },
    );

    test('When an RPC procedure runs Then its handler sees the user', () async {
      final handler = createRpcHttpHandler(
        procedures: procedures(),
        middleware: [bindUser('from-middleware')],
      );

      expect((await body(handler(rpcRequest)))['data'], {
        'user': 'from-middleware',
        'source': null,
      });
    });

    test('When the request is copied again Then the bindings are kept', () {
      final request = restRequest.copyWith(
        bindings: const RpcContextBindings.empty().withValue(_userKey, 'u1'),
      );

      expect(request.copyWith(path: '/other').bindings.get(_userKey), 'u1');
    });
  });

  group('Given bindings from the app, middleware and a context factory', () {
    test('When they share a key Then the more specific one wins', () async {
      final handler = createRpcHttpHandler(
        procedures: procedures(),
        restRoutes: routes(),
        bindings: const RpcContextBindings.empty()
            .withValue(_userKey, 'from-app')
            .withValue(_sourceKey, 'from-app'),
        middleware: [bindUser('from-middleware')],
        contextFactory: (request) => RpcContext(
          headers: request.headers,
          bindings: const RpcContextBindings.empty().withValue(
            _sourceKey,
            'from-factory',
          ),
        ),
      );

      expect(await body(handler(restRequest)), {
        'user': 'from-middleware',
        'source': 'from-factory',
      });
    });
  });
}

final class _Guard implements RpcGuard {
  _Guard(this.callback);

  final FutureOr<void> Function(RpcGuardContext) callback;

  @override
  FutureOr<void> canActivate(RpcGuardContext context) => callback(context);
}
