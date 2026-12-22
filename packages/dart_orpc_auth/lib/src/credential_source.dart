import 'package:dart_orpc_core/dart_orpc_core.dart';

/// Where a guard reads a credential from in a call's context.
abstract interface class RpcCredentialSource {
  /// The credential, or `null` when the call carries none.
  String? read(RpcContext context);
}

/// The token of an `Authorization: Bearer <token>` header (RFC 6750).
///
/// The scheme is case-insensitive. Any other scheme, or a header with no
/// token, reads as no credential. Anything after the scheme is the
/// credential, even if it can't be a token, so a guard refuses it instead of
/// treating the call as anonymous.
final class BearerTokenSource implements RpcCredentialSource {
  const BearerTokenSource();

  static final _bearer = RegExp(r'^bearer +(.+)$', caseSensitive: false);

  @override
  String? read(RpcContext context) {
    final authorization = context.headerValue('authorization');
    if (authorization == null) return null;
    return _bearer.firstMatch(authorization.trim())?.group(1);
  }
}

/// The value of the header [name], such as `x-api-key`.
final class HeaderCredentialSource implements RpcCredentialSource {
  const HeaderCredentialSource(this.name);

  final String name;

  @override
  String? read(RpcContext context) {
    final value = context.headerValue(name)?.trim();
    return value == null || value.isEmpty ? null : value;
  }
}
