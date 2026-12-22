import 'dart:convert';

import 'package:dart_orpc_auth/dart_orpc_auth.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:test/test.dart';

import 'support/tokens.dart';

final class _User {
  const _User(this.id);

  final String id;
}

const _userKey = RpcContextKey<_User>('test.user');

final class _JwtGuard extends JwtAuthGuard<_User> {
  _JwtGuard({this.source = const BearerTokenSource()});

  final RpcCredentialSource source;

  final JwtVerifier _verifier = JwtVerifier.hmac(
    utf8.encode(hmacSecret),
    clock: () => now,
  );

  @override
  JwtVerifier verifierFor(RpcContext context) => _verifier;

  @override
  RpcContextKey<_User> get principalKey => _userKey;

  @override
  RpcCredentialSource get tokenSource => source;

  @override
  Future<_User?> principal(VerifiedJwt jwt, RpcContext context) async =>
      jwt.subject == 'deleted' ? null : _User(jwt.subject!);
}

final class _StrictJwtGuard extends _JwtGuard {
  @override
  bool get acceptsBoundPrincipal => false;
}

final class _ApiKeyGuard extends ApiKeyAuthGuard<_User> {
  final _keys = ApiKeySet({'key-1': const _User('partner-1')});

  @override
  RpcContextKey<_User> get principalKey => _userKey;

  @override
  _User? principal(String apiKey, RpcContext context) => _keys[apiKey];
}

final class _OptionalJwtGuard extends _JwtGuard {
  _OptionalJwtGuard({this.acceptsBoundPrincipal = true});

  @override
  final bool acceptsBoundPrincipal;

  @override
  bool get requiresCredential => false;
}

final class _OptionalApiKeyGuard extends _ApiKeyGuard {
  @override
  bool get requiresCredential => false;
}

const _procedure = ProcedureMetadata(
  rpcMethod: 'test.call',
  controllerNamespace: 'test',
  methodName: 'call',
  outputTypeCode: 'void',
);

Future<RpcContext> _run(RpcGuard guard, Map<String, String> headers) =>
    runRpcGuards(
      [guard],
      rpcContext: RpcContext(headers: headers),
      procedure: _procedure,
    );

Future<RpcContext> _runBound(RpcGuard guard, Map<String, String> headers) =>
    runRpcGuards(
      [guard],
      rpcContext: RpcContext(
        headers: headers,
        bindings: const RpcContextBindings.empty().withValue(
          _userKey,
          const _User('bound-1'),
        ),
      ),
      procedure: _procedure,
    );

Matcher _unauthorized(String message) => throwsA(
  isA<RpcException>()
      .having((error) => error.code, 'code', RpcErrorCode.unauthorized)
      .having((error) => error.message, 'message', message),
);

void main() {
  group('Given a JwtAuthGuard', () {
    test(
      'When the bearer token is valid Then the principal is bound',
      () async {
        final context = await _run(_JwtGuard(), {
          'authorization': 'Bearer ${signToken(validClaims())}',
        });

        expect(context.requireBinding(_userKey).id, 'user-1');
      },
    );

    test(
      'When the scheme is lower case Then the token is still read',
      () async {
        final context = await _run(_JwtGuard(), {
          'authorization': 'bearer ${signToken(validClaims())}',
        });

        expect(context.binding(_userKey)?.id, 'user-1');
      },
    );

    for (final (name, headers) in [
      ('no authorization header', <String, String>{}),
      ('a Basic authorization header', {'authorization': 'Basic dTpw'}),
      ('a bearer scheme without a token', {'authorization': 'Bearer'}),
    ]) {
      test('When there is $name Then a token is required', () {
        expect(
          _run(_JwtGuard(), headers),
          _unauthorized('A bearer token is required.'),
        );
      });
    }

    test('When the token is expired Then the client gets a generic message and '
        'the reason stays server-side', () {
      final token = signToken(validClaims({'exp': seconds(now) - 3600}));

      expect(
        _run(_JwtGuard(), {'authorization': 'Bearer $token'}),
        throwsA(
          isA<RpcException>()
              .having(
                (error) => error.message,
                'message',
                'The bearer token is invalid or expired.',
              )
              .having(
                (error) => error.diagnostic,
                'diagnostic',
                isA<JwtVerificationException>().having(
                  (error) => error.failure,
                  'failure',
                  JwtFailure.expired,
                ),
              )
              .having((error) => error.toResponse().toJson(), 'response', {
                'error': {
                  'code': 'UNAUTHORIZED',
                  'message': 'The bearer token is invalid or expired.',
                },
              }),
        ),
      );
    });

    test('When the token has no principal Then the call is refused', () {
      final token = signToken(validClaims({'sub': 'deleted'}));

      expect(
        _run(_JwtGuard(), {'authorization': 'Bearer $token'}),
        _unauthorized('The bearer token is invalid or expired.'),
      );
    });

    test(
      'When the token source is a header Then it reads the token there',
      () async {
        final guard = _JwtGuard(
          source: const HeaderCredentialSource('x-session'),
        );

        final context = await _run(guard, {
          'x-session': signToken(validClaims()),
        });

        expect(context.binding(_userKey)?.id, 'user-1');
      },
    );
  });

  group('Given an ApiKeyAuthGuard', () {
    test('When the key is known Then its principal is bound', () async {
      final context = await _run(_ApiKeyGuard(), {'x-api-key': 'key-1'});

      expect(context.binding(_userKey)?.id, 'partner-1');
    });

    test('When the header is missing or blank Then a key is required', () {
      expect(
        _run(_ApiKeyGuard(), {}),
        _unauthorized('An API key is required.'),
      );
      expect(
        _run(_ApiKeyGuard(), {'x-api-key': '  '}),
        _unauthorized('An API key is required.'),
      );
    });

    test('When the key is unknown Then it is invalid', () {
      expect(
        _run(_ApiKeyGuard(), {'x-api-key': 'key-2'}),
        _unauthorized('The API key is invalid.'),
      );
    });
  });

  group('Given an ApiKeySet', () {
    test('When built from hashes Then it finds the same principals', () {
      final keys = ApiKeySet.hashed({hashApiKey('key-1'): 'partner-1'});

      expect(keys['key-1'], 'partner-1');
      expect(keys['key-10'], isNull);
      expect(keys[''], isNull);
    });

    test('When a key is empty or a hash is not SHA-256 Then it is refused', () {
      expect(() => ApiKeySet({'': 'partner'}), throwsArgumentError);
      expect(
        () => ApiKeySet.hashed({
          const [1, 2]: 'partner',
        }),
        throwsArgumentError,
      );
    });
  });

  group('Given a principal that is already bound', () {
    test('When the JwtAuthGuard runs without a token Then it keeps the bound '
        'principal', () async {
      final context = await _runBound(_JwtGuard(), const {});

      expect(context.requireBinding(_userKey).id, 'bound-1');
    });

    test('When the JwtAuthGuard sees another bearer token Then the bound '
        'principal still stands for the caller', () async {
      final context = await _runBound(_JwtGuard(), const {
        'authorization': 'Bearer not-a-jwt',
      });

      expect(context.requireBinding(_userKey).id, 'bound-1');
    });

    test('When the ApiKeyAuthGuard runs without a key Then it keeps the bound '
        'principal', () async {
      final context = await _runBound(_ApiKeyGuard(), const {});

      expect(context.requireBinding(_userKey).id, 'bound-1');
    });

    test('When the guard does not accept bound principals Then it still needs '
        'a token', () {
      expect(
        _runBound(_StrictJwtGuard(), const {}),
        _unauthorized('A bearer token is required.'),
      );
    });
  });

  group('Given guards that do not require a credential', () {
    for (final (name, headers) in [
      ('no authorization header', <String, String>{}),
      ('a Basic authorization header', {'authorization': 'Basic dTpw'}),
    ]) {
      test(
        'When a call has $name Then it continues with no principal',
        () async {
          final context = await _run(_OptionalJwtGuard(), headers);

          expect(context.binding(_userKey), isNull);
        },
      );
    }

    test('When a call has a valid token Then its principal is bound', () async {
      final context = await _run(_OptionalJwtGuard(), {
        'authorization': 'Bearer ${signToken(validClaims())}',
      });

      expect(context.requireBinding(_userKey).id, 'user-1');
    });

    for (final (name, token) in [
      (
        'an expired token',
        signToken(validClaims({'exp': seconds(now) - 3600})),
      ),
      ('a token that is not a JWT', 'not-a-jwt'),
      ('a token with a space', 'not a-jwt'),
      ('a token with no principal', signToken(validClaims({'sub': 'deleted'}))),
    ]) {
      test('When a call has $name Then it is refused', () {
        expect(
          _run(_OptionalJwtGuard(), {'authorization': 'Bearer $token'}),
          _unauthorized('The bearer token is invalid or expired.'),
        );
      });
    }

    test('When a bound principal is not accepted Then a call without a token '
        'is refused, not passed on as that principal', () {
      expect(
        _runBound(_OptionalJwtGuard(acceptsBoundPrincipal: false), const {}),
        _unauthorized('A bearer token is required.'),
      );
    });

    test(
      'When a call has no API key Then it continues with no principal',
      () async {
        final context = await _run(_OptionalApiKeyGuard(), const {});

        expect(context.binding(_userKey), isNull);
      },
    );

    test('When a call has an API key Then a known one is bound and an unknown '
        'one refused', () async {
      final context = await _run(_OptionalApiKeyGuard(), {
        'x-api-key': 'key-1',
      });

      expect(context.requireBinding(_userKey).id, 'partner-1');
      await expectLater(
        _run(_OptionalApiKeyGuard(), {'x-api-key': 'key-2'}),
        _unauthorized('The API key is invalid.'),
      );
    });
  });
}
