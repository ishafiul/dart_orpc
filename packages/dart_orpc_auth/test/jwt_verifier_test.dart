import 'dart:convert';

import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart' as jose;
import 'package:dart_orpc_auth/dart_orpc_auth.dart';
import 'package:test/test.dart';

import 'support/test_keys.dart';
import 'support/tokens.dart';

JwtVerifier _verifier({
  JwtKeyResolver? keys,
  Set<String> issuers = const {'https://issuer.test/'},
  Set<String> audiences = const {'shop-api'},
  Set<JwtAlgorithm>? algorithms,
  bool requireExpiration = true,
  DateTime? at,
}) => JwtVerifier(
  keys: keys ?? JwtKeySet([JwtKey.hmacText(hmacSecret)]),
  issuers: issuers,
  audiences: audiences,
  algorithms: algorithms,
  requireExpiration: requireExpiration,
  clock: () => at ?? now,
);

Matcher _rejectedAs(JwtFailure failure) => throwsA(
  isA<JwtVerificationException>().having(
    (error) => error.failure,
    'failure',
    failure,
  ),
);

void main() {
  group('Given a token signed with the HMAC secret', () {
    test('When verified Then its claims are returned', () async {
      final jwt = await _verifier().verify(
        signToken(validClaims({'role': 'admin'})),
      );

      expect(jwt.subject, 'user-1');
      expect(jwt.issuer, 'https://issuer.test/');
      expect(jwt.audience, ['shop-api']);
      expect(jwt.algorithm, JwtAlgorithm.hs256);
      expect(jwt.expiresAt, now.add(const Duration(hours: 1)));
      expect(jwt.issuedAt, now);
      expect(jwt.claim<String>('role'), 'admin');
      expect(jwt.claim<int>('role'), isNull);
    });

    test('When its payload is changed Then the signature fails', () {
      final parts = signToken(validClaims()).split('.');
      final forged = [
        parts[0],
        encodePart(validClaims({'sub': 'admin'})),
        parts[2],
      ].join('.');

      expect(
        _verifier().verify(forged),
        _rejectedAs(JwtFailure.invalidSignature),
      );
    });

    test('When verified with another secret Then the signature fails', () {
      final verifier = _verifier(
        keys: JwtKeySet([JwtKey.hmacText('another-secret-of-thirty-two-byt')]),
      );

      expect(
        verifier.verify(signToken(validClaims())),
        _rejectedAs(JwtFailure.invalidSignature),
      );
    });
  });

  group('Given tokens with unacceptable algorithms', () {
    test('When alg is none Then it is rejected', () {
      final token =
          '${encodePart({'alg': 'none', 'typ': 'JWT'})}.'
          '${encodePart(validClaims())}.';

      expect(
        _verifier().verify(token),
        _rejectedAs(JwtFailure.unsupportedAlgorithm),
      );
    });

    test('When an RS256 token is HMAC-signed with the RSA public key Then no '
        'key verifies it', () {
      final verifier = _verifier(
        keys: JwtKeySet([JwtKey.rsaPem(rsaPublicPem)]),
      );
      final token = signToken(
        validClaims(),
        header: {'alg': 'HS256', 'typ': 'JWT'},
        key: jose.SecretKey(rsaPublicPem),
      );

      expect(verifier.verify(token), _rejectedAs(JwtFailure.unknownKey));
    });

    test('When alg is not in the allowed algorithms Then it is rejected', () {
      expect(
        _verifier(algorithms: {JwtAlgorithm.rs256})
            .verify(signToken(validClaims())),
        _rejectedAs(JwtFailure.unsupportedAlgorithm),
      );
    });

    test('When the header has crit Then it is rejected', () {
      final token = signToken(
        validClaims(),
        header: {
          'alg': 'HS256',
          'crit': ['exp'],
        },
      );

      expect(
        _verifier().verify(token),
        _rejectedAs(JwtFailure.unsupportedAlgorithm),
      );
    });
  });

  group('Given RSA and ECDSA tokens', () {
    for (final (name, signer, key, publicKey) in [
      (
        'RS256',
        jose.JWTAlgorithm.RS256,
        rsaPrivateKey,
        () => JwtKey.rsaPem(rsaPublicPem),
      ),
      (
        'PS512',
        jose.JWTAlgorithm.PS512,
        rsaPrivateKey,
        () => JwtKey.rsaPem(rsaPublicPem, algorithm: JwtAlgorithm.ps512),
      ),
      (
        'ES256',
        jose.JWTAlgorithm.ES256,
        ec256PrivateKey,
        () => JwtKey.ecPem(ec256PublicPem),
      ),
      (
        'ES384',
        jose.JWTAlgorithm.ES384,
        ec384PrivateKey,
        () => JwtKey.ecPem(ec384PublicPem, algorithm: JwtAlgorithm.es384),
      ),
    ]) {
      test(
        'When a $name token is verified with its public key Then it passes',
        () async {
          final verifier = _verifier(keys: JwtKeySet([publicKey()]));

          final jwt = await verifier.verify(
            signToken(validClaims(), signer: signer, key: key),
          );

          expect(jwt.algorithm.jwaName, name);
        },
      );
    }

    test('When an RS256 token is signed by another key Then it fails', () {
      final verifier = _verifier(
        keys: JwtKeySet([JwtKey.rsaPem(rsaPublicPem)]),
      );
      final token = signToken(
        validClaims(),
        signer: jose.JWTAlgorithm.RS256,
        key: otherRsaPrivateKey,
      );

      expect(verifier.verify(token), _rejectedAs(JwtFailure.invalidSignature));
    });
  });

  group('Given keys selected by kid', () {
    late JwtVerifier verifier;

    setUp(() {
      verifier = _verifier(
        keys: JwtKeySet([
          JwtKey.rsaPem(rsaPublicPem, id: 'old'),
          JwtKey.rsaPem(otherRsaPublicPem, id: 'new'),
        ]),
      );
    });

    test('When a token names a listed kid Then that key verifies it', () async {
      final token = signToken(
        validClaims(),
        signer: jose.JWTAlgorithm.RS256,
        key: otherRsaPrivateKey,
        keyId: 'new',
      );

      expect((await verifier.verify(token)).keyId, 'new');
    });

    test('When a token names the wrong kid for its key Then it fails', () {
      final token = signToken(
        validClaims(),
        signer: jose.JWTAlgorithm.RS256,
        key: otherRsaPrivateKey,
        keyId: 'old',
      );

      expect(verifier.verify(token), _rejectedAs(JwtFailure.invalidSignature));
    });

    test('When a token names an unknown kid Then it fails', () {
      final token = signToken(
        validClaims(),
        signer: jose.JWTAlgorithm.RS256,
        key: rsaPrivateKey,
        keyId: 'gone',
      );

      expect(verifier.verify(token), _rejectedAs(JwtFailure.unknownKey));
    });

    test('When a token has no kid Then every key is tried', () async {
      final token = signToken(
        validClaims(),
        signer: jose.JWTAlgorithm.RS256,
        key: otherRsaPrivateKey,
      );

      expect((await verifier.verify(token)).subject, 'user-1');
    });
  });

  group('Given time claims', () {
    final expiry = now.add(const Duration(hours: 1));
    final token = signToken(validClaims());

    test('When exp passed within the leeway Then it is accepted', () async {
      final verifier = _verifier(at: expiry.add(const Duration(seconds: 29)));

      expect((await verifier.verify(token)).subject, 'user-1');
    });

    test('When exp passed beyond the leeway Then it is expired', () {
      final verifier = _verifier(at: expiry.add(const Duration(seconds: 30)));

      expect(verifier.verify(token), _rejectedAs(JwtFailure.expired));
    });

    test('When nbf is ahead beyond the leeway Then it is not yet valid', () {
      final token = signToken(
        validClaims({'nbf': seconds(now.add(const Duration(minutes: 1)))}),
      );

      expect(_verifier().verify(token), _rejectedAs(JwtFailure.notYetValid));
    });

    test('When exp is missing Then it is rejected unless allowed', () async {
      final token = signToken({...validClaims()}..remove('exp'));

      await expectLater(
        _verifier().verify(token),
        _rejectedAs(JwtFailure.expired),
      );
      expect(
        (await _verifier(requireExpiration: false).verify(token)).expiresAt,
        isNull,
      );
    });

    test('When exp is not a number Then the claim is invalid', () {
      final token = signToken(validClaims({'exp': 'tomorrow'}));

      expect(_verifier().verify(token), _rejectedAs(JwtFailure.invalidClaim));
    });

    test('When exp is out of range Then the claim is invalid', () {
      final token = signToken(validClaims({'exp': 1e300}));

      expect(_verifier().verify(token), _rejectedAs(JwtFailure.invalidClaim));
    });

    test(
      'When exp is the last date there is Then the token is valid',
      () async {
        final token = signToken(validClaims({'exp': 8.64e12}));

        expect(
          (await _verifier().verify(token)).expiresAt,
          DateTime.fromMillisecondsSinceEpoch(8640000000000000, isUtc: true),
        );
      },
    );

    test('When exp is the first date there is Then the token expired', () {
      final token = signToken(validClaims({'exp': -8.64e12}));

      expect(_verifier().verify(token), _rejectedAs(JwtFailure.expired));
    });
  });

  group('Given issuer and audience checks', () {
    test('When iss is another issuer Then it is rejected', () {
      final token = signToken(validClaims({'iss': 'https://evil.test/'}));

      expect(_verifier().verify(token), _rejectedAs(JwtFailure.invalidIssuer));
    });

    test('When iss is missing and issuers are set Then it is rejected', () {
      final token = signToken({...validClaims()}..remove('iss'));

      expect(_verifier().verify(token), _rejectedAs(JwtFailure.invalidIssuer));
    });

    test('When aud is a list naming the API Then it is accepted', () async {
      final token = signToken(
        validClaims({
          'aud': ['other', 'shop-api'],
        }),
      );

      expect((await _verifier().verify(token)).audience, ['other', 'shop-api']);
    });

    test('When aud names another API Then it is rejected', () {
      final token = signToken(validClaims({'aud': 'other'}));

      expect(
        _verifier().verify(token),
        _rejectedAs(JwtFailure.invalidAudience),
      );
    });

    test('When jti is not a string Then the claim is invalid', () {
      final token = signToken(validClaims({'jti': 7}));

      expect(_verifier().verify(token), _rejectedAs(JwtFailure.invalidClaim));
    });

    test('When aud is not a string or strings Then the claim is invalid', () {
      final token = signToken(validClaims({'aud': 7}));

      expect(_verifier().verify(token), _rejectedAs(JwtFailure.invalidClaim));
    });

    test(
      'When no issuers or audiences are set Then any are accepted',
      () async {
        final token = signToken(validClaims({'iss': 'x', 'aud': 'y'}));

        expect(
          (await _verifier(issuers: {}, audiences: {}).verify(token)).issuer,
          'x',
        );
      },
    );
  });

  group('Given malformed tokens', () {
    for (final (name, token) in [
      ('two parts', 'a.b'),
      ('a header that is not base64url', 'a+b.${encodePart({})}.c'),
      (
        'a header that is not JSON',
        '${base64Url.encode(utf8.encode('x'))}.e30.c',
      ),
      ('a header that is a list', '${encodePart([])}.e30.c'),
      (
        'a signature that is not base64url',
        '${encodePart({'alg': 'HS256'})}.e30.!',
      ),
      (
        'a numeric kid',
        signToken(validClaims(), header: {'alg': 'HS256', 'kid': 1}),
      ),
      ('more than 8192 characters', 'a' * 8193),
    ]) {
      test('When it has $name Then it is malformed', () {
        expect(_verifier().verify(token), _rejectedAs(JwtFailure.malformed));
      });
    }
  });

  group('Given verifier options', () {
    test('When no algorithms are allowed Then construction fails', () {
      expect(() => _verifier(algorithms: {}), throwsArgumentError);
    });

    test('When the leeway is negative Then construction fails', () {
      expect(
        () => JwtVerifier(
          keys: JwtKeySet(const []),
          leeway: const Duration(seconds: -1),
        ),
        throwsArgumentError,
      );
    });

    test(
      'When built with JwtVerifier.hmac Then it verifies HS256 tokens',
      () async {
        final verifier = JwtVerifier.hmac(
          utf8.encode(hmacSecret),
          clock: () => now,
        );

        expect(
          (await verifier.verify(signToken(validClaims()))).subject,
          'user-1',
        );
        expect(verifier.algorithms, {JwtAlgorithm.hs256});
      },
    );
  });
}
