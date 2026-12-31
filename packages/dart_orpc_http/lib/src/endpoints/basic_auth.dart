import 'dart:convert';
import 'dart:io';

import '../message/rpc_http_request.dart';
import '../message/rpc_http_response.dart';
import 'endpoint_options.dart';

/// The refusal of [request], or null when it has the credentials.
RpcHttpResponse? requireBasicAuth(
  RpcHttpRequest request,
  RpcHttpBasicAuth basicAuth,
) {
  final authorization = lookupRestHeader(request.headers, 'authorization');
  if (authorization == null) {
    return _unauthorizedResponse(basicAuth.realm);
  }

  const prefix = 'basic ';
  if (authorization.length < prefix.length ||
      authorization.substring(0, prefix.length).toLowerCase() != prefix) {
    return _unauthorizedResponse(basicAuth.realm);
  }

  final encoded = authorization.substring(prefix.length).trim();
  if (encoded.isEmpty) {
    return _unauthorizedResponse(basicAuth.realm);
  }

  late final String decoded;
  try {
    decoded = utf8.decode(base64Decode(encoded));
  } catch (_) {
    return _unauthorizedResponse(basicAuth.realm);
  }

  final separatorIndex = decoded.indexOf(':');
  if (separatorIndex == -1) {
    return _unauthorizedResponse(basicAuth.realm);
  }

  // Compares both either way, so the time does not tell which one is wrong.
  final hasUsername = _equalInConstantTime(
    decoded.substring(0, separatorIndex),
    basicAuth.username,
  );
  final hasPassword = _equalInConstantTime(
    decoded.substring(separatorIndex + 1),
    basicAuth.password,
  );
  if (!hasUsername || !hasPassword) {
    return _unauthorizedResponse(basicAuth.realm);
  }

  return null;
}

/// Whether [sent] is [secret]. Its time depends on the length of [sent] only,
/// not on how much of it is right, so it can't be used to guess [secret].
bool _equalInConstantTime(String sent, String secret) {
  final left = utf8.encode(sent);
  final right = utf8.encode('$secret\x00');
  var difference = left.length ^ (right.length - 1);
  for (var index = 0; index < left.length; index++) {
    difference |= left[index] ^ right[index % right.length];
  }
  return difference == 0;
}

RpcHttpResponse _unauthorizedResponse(String realm) {
  final escapedRealm = realm.replaceAll('"', r'\"');
  return RpcHttpResponse(
    statusCode: HttpStatus.unauthorized,
    headers: {
      'content-type': 'text/plain; charset=utf-8',
      'www-authenticate': 'Basic realm="$escapedRealm"',
    },
    body: 'Unauthorized',
  );
}
