import 'dart:convert';
import 'dart:typed_data';

final _alphabet = RegExp(r'^[A-Za-z0-9_-]*$');

/// [value] decoded as unpadded base64url (RFC 7515), or `null` when it is
/// not.
Uint8List? decodeBase64Url(String value) {
  if (!_alphabet.hasMatch(value) || value.length % 4 == 1) return null;
  try {
    return base64Url.decode(base64Url.normalize(value));
  } on FormatException {
    return null;
  }
}

/// [bytes] as unpadded base64url (RFC 7515).
String encodeBase64Url(List<int> bytes) =>
    base64Url.encode(bytes).replaceAll('=', '');
