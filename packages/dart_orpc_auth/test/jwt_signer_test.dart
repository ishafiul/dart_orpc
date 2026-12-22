import 'dart:convert';

import 'package:dart_orpc_auth/dart_orpc_auth.dart';
import 'package:test/test.dart';

import 'support/tokens.dart';

final _secret = utf8.encode(hmacSecret);

JsonPart _part(String token, int index) => jsonDecode(
  utf8.decode(base64Url.decode(base64Url.normalize(token.split('.')[index]))),
) as JsonPart;

typedef JsonPart = Map<String, Object?>;

Matcher _argumentError(String name) =>
    throwsA(isA<ArgumentError>().having((error) => error.name, 'name', name));

void main() {
  group('Given a JwtSigner', () {
    final signer = JwtSigner.hmac(
      _secret,
      issuer: 'https://issuer.test/',
      audiences: {'shop-api'},
      lifetime: const Duration(minutes: 15),
      clock: () => now,
    );

    test('When it signs Then JwtVerifier.hmac accepts the token', () async {
      final token = signer.sign(
        subject: 'user-1',
        id: 'token-1',
        claims: {
          'role': 'staff',
          'scopes': ['order.read'],
        },
      );

      final jwt = await JwtVerifier.hmac(
        _secret,
        issuers: {'https://issuer.test/'},
        audiences: {'shop-api'},
        clock: () => now,
      ).verify(token);

      expect(jwt.subject, 'user-1');
      expect(jwt.id, 'token-1');
      expect(jwt.issuedAt, now);
      expect(jwt.expiresAt, now.add(const Duration(minutes: 15)));
      expect(jwt.claim<String>('role'), 'staff');
      expect(jwt.claims['scopes'], ['order.read']);
    });

    test('When the lifetime passes Then the token is rejected', () {
      final token = signer.sign(subject: 'user-1');

      expect(
        JwtVerifier.hmac(
          _secret,
          leeway: Duration.zero,
          clock: () => now.add(const Duration(minutes: 15)),
        ).verify(token),
        throwsA(
          isA<JwtVerificationException>().having(
            (error) => error.failure,
            'failure',
            JwtFailure.expired,
          ),
        ),
      );
    });

    test('When a call gives a lifetime and notBefore Then they are used', () {
      final start = now.add(const Duration(minutes: 5));
      final claims = _part(
        signer.sign(notBefore: start, lifetime: const Duration(days: 1)),
        1,
      );

      expect(claims['nbf'], seconds(start));
      expect(claims['exp'], seconds(now.add(const Duration(days: 1))));
    });

    test('When optional claims are not given Then they are left out', () {
      final token = JwtSigner.hmac(_secret, clock: () => now).sign();

      expect(_part(token, 0), {'alg': 'HS256', 'typ': 'JWT'});
      expect(_part(token, 1).keys, unorderedEquals(['iat', 'exp']));
    });

    test('When there are several audiences Then aud is a list', () {
      final token = JwtSigner.hmac(_secret, audiences: {'a', 'b'}).sign();

      expect(_part(token, 1)['aud'], ['a', 'b']);
    });

    for (final name in ['iss', 'sub', 'aud', 'exp', 'nbf', 'iat', 'jti']) {
      test('When claims set $name Then signing fails', () {
        expect(() => signer.sign(claims: {name: 1}), _argumentError('claims'));
      });
    }

    test('When a lifetime is under a second Then it is refused', () {
      expect(
        () => JwtSigner.hmac(_secret, lifetime: Duration.zero),
        _argumentError('lifetime'),
      );
      expect(
        () => signer.sign(lifetime: const Duration(seconds: -1)),
        _argumentError('lifetime'),
      );
    });

    test('When it is printed Then the secret stays out', () {
      expect(
        JwtSigner.hmac(_secret, keyId: 'k1').toString(),
        'JwtSigner(HS256, k1)',
      );
    });
  });

  for (final algorithm in [
    JwtAlgorithm.hs256,
    JwtAlgorithm.hs384,
    JwtAlgorithm.hs512,
  ]) {
    test('Given ${algorithm.jwaName} and a key id When it signs Then a '
        'verifier with that key accepts the token', () async {
      final secret = List.generate(64, (index) => index);
      final token = JwtSigner.hmac(
        secret,
        algorithm: algorithm,
        keyId: 'new',
      ).sign(subject: 'user-1');
      final verifier = JwtVerifier(
        keys: JwtKeySet([
          JwtKey.hmac(List.filled(64, 1), algorithm: algorithm, id: 'old'),
          JwtKey.hmac(secret, algorithm: algorithm, id: 'new'),
        ]),
      );

      final jwt = await verifier.verify(token);

      expect(jwt.keyId, 'new');
      expect(jwt.algorithm, algorithm);
    });
  }

  test('Given a short secret or an RSA algorithm When a signer is made Then it '
      'is refused', () {
    expect(() => JwtSigner.hmac([1, 2, 3]), _argumentError('secret'));
    expect(
      () => JwtSigner.hmac(_secret, algorithm: JwtAlgorithm.rs256),
      _argumentError('algorithm'),
    );
  });
}
