import 'dart:convert';
import 'dart:typed_data';

import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart' as jose;

import 'test_keys.dart';

/// A 32-byte HMAC secret.
const hmacSecret = 'a-test-secret-of-thirty-two-byte';

final now = DateTime.utc(2026, 12, 15, 12);

int seconds(DateTime time) => time.millisecondsSinceEpoch ~/ 1000;

/// Claims valid at [now] for an hour.
Map<String, Object?> validClaims([Map<String, Object?> extra = const {}]) => {
  'sub': 'user-1',
  'iss': 'https://issuer.test/',
  'aud': 'shop-api',
  'iat': seconds(now),
  'exp': seconds(now.add(const Duration(hours: 1))),
  ...extra,
};

String encodePart(Object? json) =>
    base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');

/// A compact token over [header] and [claims], signed by [signer] with
/// [key]; [header] defaults to `{"alg": signer.name, "typ": "JWT"}`.
String signToken(
  Map<String, Object?> claims, {
  jose.JWTAlgorithm signer = jose.JWTAlgorithm.HS256,
  jose.JWTKey? key,
  Map<String, Object?>? header,
  String? keyId,
}) {
  final headerPart = encodePart(
    header ?? {'alg': signer.name, 'typ': 'JWT', 'kid': ?keyId},
  );
  final payloadPart = encodePart(claims);
  final signature = signer.sign(
    key ?? jose.SecretKey(hmacSecret),
    Uint8List.fromList(ascii.encode('$headerPart.$payloadPart')),
  );
  return '$headerPart.$payloadPart.'
      '${base64Url.encode(signature).replaceAll('=', '')}';
}

final rsaPrivateKey = jose.RSAPrivateKey(rsaPrivatePem);
final otherRsaPrivateKey = jose.RSAPrivateKey(otherRsaPrivatePem);
final ec256PrivateKey = jose.ECPrivateKey(ec256PrivatePem);
final ec384PrivateKey = jose.ECPrivateKey(ec384PrivatePem);
