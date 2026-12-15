import 'package:dart_orpc_auth/dart_orpc_auth.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:test/test.dart';

final class _Client {
  const _Client(this.scopes);

  final Set<String> scopes;
}

const _clientKey = RpcContextKey<_Client>('test.client');
const _scopesKey = 'scopes';

/// Enforces `{"scope": "..."}` declarations, like an OAuth scope check.
base class _ScopeGuard extends MetadataPolicyGuard<_Client, String> {
  @override
  RpcContextKey<_Client> get principalKey => _clientKey;

  @override
  String get metadataKey => _scopesKey;

  @override
  String parse(JsonObject metadata) => switch (metadata['scope']) {
    final String scope when scope.isNotEmpty => scope,
    _ => throw ArgumentError.value(metadata, 'metadata', 'needs "scope"'),
  };

  @override
  bool check(_Client client, String scope, RpcGuardContext context) =>
      client.scopes.contains(scope);
}

final class _ExplainingScopeGuard extends _ScopeGuard {
  @override
  RpcException deny(String scope, RpcGuardContext context) =>
      RpcException.forbidden('The token lacks the "$scope" scope.');
}

final class _FormatGuard extends _ScopeGuard {
  @override
  String parse(JsonObject metadata) => throw const FormatException('bad');
}

final class _BrokenGuard extends _ScopeGuard {
  @override
  String parse(JsonObject metadata) => throw StateError('bug in parse');
}

final class _AllAtOnceGuard extends _ScopeGuard {
  List<String>? seen;

  @override
  Future<void> enforce(
    _Client client,
    List<String> scopes,
    RpcGuardContext context,
  ) async {
    seen = scopes;
    if (!client.scopes.containsAll(scopes)) {
      throw RpcException.forbidden('Missing scopes.');
    }
  }
}

Future<RpcContext> _run(
  RpcGuard guard,
  List<JsonObject> declarations, {
  _Client? client,
}) => runRpcGuards(
  [guard],
  rpcContext: RpcContext(
    headers: const {},
    bindings: client == null
        ? const RpcContextBindings.empty()
        : const RpcContextBindings.empty().withValue(_clientKey, client),
  ),
  procedure: ProcedureMetadata(
    rpcMethod: 'report.export',
    controllerNamespace: 'report',
    methodName: 'export',
    outputTypeCode: 'void',
    customMetadata: [
      for (final value in declarations)
        ProcedureCustomMetadata(key: _scopesKey, value: value),
    ],
  ),
);

Matcher _throwsRpc(RpcErrorCode code, {String? message}) => throwsA(
  isA<RpcException>()
      .having((error) => error.code, 'code', code)
      .having((error) => error.message, 'message', message ?? isA<String>()),
);

const _exportScope = <JsonObject>[
  {'scope': 'reports:export'},
];

void main() {
  group('Given a procedure without declarations', () {
    test('When nobody is bound Then the call passes', () async {
      await expectLater(_run(_ScopeGuard(), const []), completes);
    });
  });

  group('Given a procedure that declares a scope', () {
    test('When nobody is bound Then it is UNAUTHORIZED', () {
      expect(
        _run(_ScopeGuard(), _exportScope),
        _throwsRpc(RpcErrorCode.unauthorized),
      );
    });

    test('When the client has the scope Then the call passes', () async {
      await expectLater(
        _run(
          _ScopeGuard(),
          _exportScope,
          client: const _Client({'reports:export'}),
        ),
        completes,
      );
    });

    test('When the client lacks it Then it is FORBIDDEN without details', () {
      expect(
        _run(_ScopeGuard(), _exportScope, client: const _Client({})),
        _throwsRpc(RpcErrorCode.forbidden, message: 'Access denied.'),
      );
    });

    test('When deny is overridden Then its error is thrown', () {
      expect(
        _run(_ExplainingScopeGuard(), _exportScope, client: const _Client({})),
        _throwsRpc(
          RpcErrorCode.forbidden,
          message: 'The token lacks the "reports:export" scope.',
        ),
      );
    });
  });

  group('Given controller and method declarations', () {
    const declarations = <JsonObject>[
      {'scope': 'reports:read'},
      {'scope': 'reports:export'},
    ];

    test('When the client meets one Then it is FORBIDDEN', () {
      expect(
        _run(
          _ScopeGuard(),
          declarations,
          client: const _Client({'reports:read'}),
        ),
        _throwsRpc(RpcErrorCode.forbidden),
      );
    });

    test('When enforce is overridden Then it gets every declaration', () async {
      final guard = _AllAtOnceGuard();

      await _run(
        guard,
        declarations,
        client: const _Client({'reports:read', 'reports:export'}),
      );

      expect(guard.seen, ['reports:read', 'reports:export']);
    });
  });

  group('Given malformed declarations', () {
    test(
      'When parse throws ArgumentError Then it fails closed as INTERNAL_ERROR',
      () {
        expect(
          _run(_ScopeGuard(), const [
            {'scope': ''},
          ], client: const _Client({''})),
          throwsA(
            isA<RpcException>()
                .having((e) => e.code, 'code', RpcErrorCode.internalError)
                .having((e) => e.message, 'message', 'Internal server error.')
                .having(
                  (e) => '${e.diagnostic}',
                  'diagnostic',
                  allOf(contains('"scopes"'), contains('report.export')),
                ),
          ),
        );
      },
    );

    test('When parse throws FormatException Then it is INTERNAL_ERROR', () {
      expect(
        _run(_FormatGuard(), _exportScope),
        _throwsRpc(RpcErrorCode.internalError),
      );
    });

    test('When parse fails some other way Then the error is not hidden', () {
      expect(_run(_BrokenGuard(), _exportScope), throwsStateError);
    });
  });
}
