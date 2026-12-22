import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart' as jose;
import 'package:dart_orpc_auth/dart_orpc_auth.dart';
import 'package:test/test.dart';

import 'support/test_keys.dart';
import 'support/tokens.dart';

Map<String, Object?> _rsaJwk({String kid = 'rsa-1', String? alg = 'RS256'}) => {
  ...jose.RSAPublicKey(rsaPublicPem).toJWK(keyID: kid),
  'alg': ?alg,
};

Map<String, Object?> _ecJwk({String kid = 'ec-1'}) =>
    jose.ECPublicKey(ec256PublicPem).toJWK(keyID: kid);

JwtVerifier _verifier(JwtKeyResolver keys, {DateTime Function()? clock}) =>
    JwtVerifier(keys: keys, clock: clock ?? () => now);

void main() {
  group('Given HMAC keys', () {
    test('When the secret is shorter than the hash Then it is refused', () {
      expect(() => JwtKey.hmacText('short'), throwsArgumentError);
      expect(
        () => JwtKey.hmacText(hmacSecret, algorithm: JwtAlgorithm.hs512),
        throwsArgumentError,
      );
    });

    test('When given an RSA algorithm Then it is refused', () {
      expect(
        () => JwtKey.hmacText(hmacSecret, algorithm: JwtAlgorithm.rs256),
        throwsArgumentError,
      );
    });
  });

  group('Given PEM keys', () {
    test('When an RSA key has under 2048 bits Then it is refused', () {
      expect(() => JwtKey.rsaPem(rsa1024PublicPem), throwsArgumentError);
    });

    test('When the PEM is not a key Then it is refused', () {
      expect(() => JwtKey.rsaPem('not a key'), throwsArgumentError);
      expect(() => JwtKey.ecPem('not a key'), throwsArgumentError);
    });

    test('When an EC key is on another curve than the algorithm Then it is refused', () {
      expect(
        () => JwtKey.ecPem(ec384PublicPem, algorithm: JwtAlgorithm.es256),
        throwsArgumentError,
      );
    });
  });

  group('Given JSON Web Keys', () {
    test('When an RSA JWK is read Then it verifies its tokens', () async {
      final key = JwtKey.fromJwk(_rsaJwk());
      final token = signToken(
        validClaims(),
        signer: jose.JWTAlgorithm.RS256,
        key: rsaPrivateKey,
        keyId: 'rsa-1',
      );

      expect(key.id, 'rsa-1');
      expect(key.algorithm, JwtAlgorithm.rs256);
      expect(
        (await _verifier(JwtKeySet([key])).verify(token)).subject,
        'user-1',
      );
    });

    test('When an EC JWK is read Then it verifies its tokens', () async {
      final key = JwtKey.fromJwk(_ecJwk());
      final token = signToken(
        validClaims(),
        signer: jose.JWTAlgorithm.ES256,
        key: ec256PrivateKey,
        keyId: 'ec-1',
      );

      expect(key.algorithm, JwtAlgorithm.es256);
      expect(
        (await _verifier(JwtKeySet([key])).verify(token)).subject,
        'user-1',
      );
    });

    test('When an oct JWK is read Then it is an HMAC key', () {
      final key = JwtKey.fromJwk({
        'kty': 'oct',
        'alg': 'HS256',
        'k': base64Url.encode(utf8.encode(hmacSecret)).replaceAll('=', ''),
      });

      expect(key.algorithm, JwtAlgorithm.hs256);
    });

    test('When a JWK has no alg Then the argument supplies it', () {
      expect(() => JwtKey.fromJwk(_rsaJwk(alg: null)), throwsArgumentError);
      expect(
        JwtKey.fromJwk(
          _rsaJwk(alg: null),
          algorithm: JwtAlgorithm.ps256,
        ).algorithm,
        JwtAlgorithm.ps256,
      );
    });

    for (final (name, jwk) in <(String, Map<String, Object?>)>[
      ('a secret that is not base64url', {'k': 'the+secret'}),
      ('another use', {'k': 'the-secret', 'use': 'enc'}),
      ('a kid that is no string', {'k': 'the-secret', 'kid': 1}),
      ('no kty', {'k': 'the-secret', 'kty': null}),
      ('too short a secret', {'k': 'the-secret'}),
    ]) {
      test('When an oct JWK has $name Then the error does not show the '
          'secret', () {
        expect(
          () => JwtKey.fromJwk({'kty': 'oct', 'alg': 'HS256', ...jwk}),
          throwsA(
            isA<ArgumentError>().having(
              (error) => '$error',
              'text',
              isNot(anyOf(contains('the+secret'), contains('the-secret'))),
            ),
          ),
        );
      });
    }

    for (final (name, jwk) in [
      ('an encryption key', {..._rsaJwk(), 'use': 'enc'}),
      ('an alg that does not fit the key', {..._rsaJwk(), 'alg': 'ES256'}),
      ('an unsupported alg', {..._rsaJwk(), 'alg': 'EdDSA'}),
      ('a non-string kid', {..._rsaJwk(), 'kid': 1}),
      ('a modulus that is not base64url', {..._rsaJwk(), 'n': 'a+b'}),
      ('a curve that does not fit the alg', {..._ecJwk(), 'crv': 'P-384'}),
      ('a point off the curve', {..._ecJwk(), 'y': _ecJwk()['x']}),
    ]) {
      test('When a JWK has $name Then it is refused', () {
        expect(() => JwtKey.fromJwk(jwk), throwsArgumentError);
      });
    }
  });

  group('Given a JSON Web Key Set', () {
    test('When read Then unusable keys are skipped', () {
      final keys = JwtKeySet.fromJwks({
        'keys': [
          _rsaJwk(),
          {..._rsaJwk(kid: 'enc'), 'use': 'enc'},
          {'kty': 'OKP', 'crv': 'Ed25519', 'x': 'AA'},
          'not a key',
          _ecJwk(),
        ],
      });

      expect(keys.keys.map((key) => key.id), ['rsa-1', 'ec-1']);
    });

    test('When keys have no alg Then RSA ones are for RS256 and EC ones for '
        'their curve', () async {
      final keys = JwtKeySet.fromJwks({
        'keys': [
          _rsaJwk(alg: null),
          {..._ecJwk()}..remove('alg'),
          {'kty': 'oct', 'k': base64Url.encode(utf8.encode(hmacSecret))},
        ],
      });

      expect(keys.keys.map((key) => key.algorithm), [
        JwtAlgorithm.rs256,
        JwtAlgorithm.es256,
      ]);
      final token = signToken(
        validClaims(),
        signer: jose.JWTAlgorithm.RS256,
        key: rsaPrivateKey,
        keyId: 'rsa-1',
      );
      expect((await _verifier(keys).verify(token)).subject, 'user-1');
    });

    test('When two of its keys share a kid Then both can verify', () async {
      final keys = JwtKeySet.fromJwks({
        'keys': [
          {
            ...jose.RSAPublicKey(otherRsaPublicPem).toJWK(keyID: 'rsa-1'),
            'alg': 'RS256',
          },
          _rsaJwk(),
        ],
      });
      final token = signToken(
        validClaims(),
        signer: jose.JWTAlgorithm.RS256,
        key: rsaPrivateKey,
        keyId: 'rsa-1',
      );

      expect((await _verifier(keys).verify(token)).subject, 'user-1');
    });

    test('When it has no keys list Then it is a FormatException', () {
      expect(() => JwtKeySet.fromJwks({}), throwsFormatException);
    });

    test('When two keys share an id Then the set is refused', () {
      expect(
        () => JwtKeySet([
          JwtKey.rsaPem(rsaPublicPem, id: 'a'),
          JwtKey.rsaPem(otherRsaPublicPem, id: 'a'),
        ]),
        throwsArgumentError,
      );
    });
  });

  group('Given a remote JWKS', () {
    late List<Map<String, Object?>> served;
    late int fetches;
    late DateTime clock;
    late RemoteJwks jwks;

    setUp(() {
      served = [_rsaJwk(kid: 'old')];
      fetches = 0;
      clock = now;
      jwks = RemoteJwks(
        Uri.parse('https://issuer.test/jwks.json'),
        clock: () => clock,
        fetch: (uri) async {
          fetches++;
          return {'keys': served};
        },
      );
    });

    String tokenFor(String kid) => signToken(
      validClaims(),
      signer: jose.JWTAlgorithm.RS256,
      key: rsaPrivateKey,
      keyId: kid,
    );

    test('When keys are needed twice Then they are fetched once', () async {
      final verifier = _verifier(jwks, clock: () => clock);

      await verifier.verify(tokenFor('old'));
      await verifier.verify(tokenFor('old'));

      expect(fetches, 1);
    });

    test(
      'When concurrent calls need keys Then one fetch serves them',
      () async {
        final verifier = _verifier(jwks, clock: () => clock);

        await Future.wait([
          verifier.verify(tokenFor('old')),
          verifier.verify(tokenFor('old')),
        ]);

        expect(fetches, 1);
      },
    );

    test(
      'When the provider rotates to a new kid Then it is fetched at once',
      () async {
        final verifier = _verifier(jwks, clock: () => clock);
        await verifier.verify(tokenFor('old'));
        served = [_rsaJwk(kid: 'new')];
        clock = clock.add(const Duration(seconds: 30));

        final jwt = await verifier.verify(tokenFor('new'));

        expect(jwt.keyId, 'new');
        expect(fetches, 2);
      },
    );

    test(
      'When unknown kids arrive quickly Then refetches are rate limited',
      () async {
        final verifier = _verifier(jwks, clock: () => clock);
        await verifier.verify(tokenFor('old'));
        clock = clock.add(const Duration(seconds: 30));

        for (var attempt = 0; attempt < 3; attempt++) {
          await expectLater(
            verifier.verify(tokenFor('forged-$attempt')),
            throwsA(isA<JwtVerificationException>()),
          );
        }

        expect(fetches, 2);
      },
    );

    test(
      'When the cache is stale and the refetch fails Then cached keys are used',
      () async {
        final failing = RemoteJwks(
          Uri.parse('https://issuer.test/jwks.json'),
          clock: () => clock,
          fetch: (uri) async {
            fetches++;
            if (fetches > 1) throw StateError('offline');
            return {'keys': served};
          },
        );
        final verifier = _verifier(failing, clock: () => clock);
        await verifier.verify(tokenFor('old'));
        clock = clock.add(const Duration(minutes: 11));

        final jwt = await verifier.verify(tokenFor('old'));

        expect(jwt.keyId, 'old');
        expect(fetches, 2);
      },
    );

    test('When the first fetch fails Then the error is thrown', () {
      final failing = RemoteJwks(
        Uri.parse('https://issuer.test/jwks.json'),
        fetch: (uri) async => throw StateError('offline'),
      );

      expect(
        _verifier(failing).verify(tokenFor('old')),
        throwsA(isA<StateError>()),
      );
    });

    test('When the first fetch fails Then the provider is asked again after '
        'a second', () async {
      var online = false;
      final failing = RemoteJwks(
        Uri.parse('https://issuer.test/jwks.json'),
        clock: () => clock,
        fetch: (uri) async {
          fetches++;
          return online ? {'keys': served} : throw StateError('offline');
        },
      );
      final verifier = _verifier(failing, clock: () => clock);

      for (var call = 0; call < 5; call++) {
        await expectLater(
          verifier.verify(tokenFor('old')),
          throwsA(isA<StateError>()),
        );
      }
      expect(fetches, 1);

      online = true;
      clock = clock.add(const Duration(seconds: 1));
      expect((await verifier.verify(tokenFor('old'))).keyId, 'old');
      expect(fetches, 2);
    });
  });

  group('Given an identity provider that misbehaves', () {
    Future<Uri> serve(void Function(Socket client) answer) async {
      final server = await ServerSocket.bind('127.0.0.1', 0);
      addTearDown(server.close);
      server.listen((client) {
        addTearDown(client.destroy);
        client.listen((_) {}, onError: (_) {});
        client.done.ignore();
        answer(client);
      });
      return Uri.parse('http://127.0.0.1:${server.port}/jwks.json');
    }

    Future<void> fetch(Uri uri) => RemoteJwks(
      uri,
      fetchTimeout: const Duration(milliseconds: 300),
    ).keysFor(algorithm: JwtAlgorithm.rs256, keyId: 'a');

    test('When its answer stalls Then the fetch times out', () async {
      final uri = await serve(
        (client) =>
            client.write('HTTP/1.1 200 OK\r\ncontent-length: 100\r\n\r\n{'),
      );

      await expectLater(fetch(uri), throwsA(isA<TimeoutException>()));
    });

    test('When its answer is huge Then the fetch fails', () async {
      final uri = await serve(
        (client) => client
          ..write('HTTP/1.1 200 OK\r\ncontent-length: 2000000\r\n\r\n')
          ..add(List.filled(2000000, 0x20)),
      );

      await expectLater(fetch(uri), throwsA(isA<HttpException>()));
    });
  });
}
