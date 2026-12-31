import 'dart:convert';

import 'package:dart_orpc_auth/dart_orpc_auth.dart';

/// Signs a token for a user, then verifies it as a guard does on each call.
Future<void> main() async {
  // Read the secret from the environment in a real app.
  final secret = utf8.encode('example-only-secret-of-32-bytes-or-more');

  final signer = JwtSigner.hmac(
    secret,
    issuer: 'https://shop.example/',
    audiences: {'shop-api'},
    lifetime: const Duration(minutes: 15),
  );
  final token = signer.sign(subject: 'user-1', claims: {'role': 'admin'});

  final verifier = JwtVerifier.hmac(
    secret,
    issuers: {'https://shop.example/'},
    audiences: {'shop-api'},
  );
  final jwt = await verifier.verify(token);
  print('${jwt.subject} is ${jwt.claims['role']}');
}
