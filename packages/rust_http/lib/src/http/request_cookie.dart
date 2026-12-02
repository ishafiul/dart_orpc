import 'dart:io';

/// A cookie of a request, read from its Cookie header.
///
/// It behaves like the `Cookie(name, value)` dart:io gives a request, but
/// is cheaper: the pair was checked while parsing, so it is not checked
/// again, and the value is cut from the header only when read. The first
/// change makes a real [Cookie], which checks the new values as dart:io
/// does, and the cookie forwards to it from then on.
final class RequestCookie implements Cookie {
  /// The cookie `name` with the value at `header[valueStart..valueEnd]`.
  /// The caller has checked both.
  RequestCookie(this._name, this._header, this._valueStart, this._valueEnd);

  final String _name;
  final String _header;
  final int _valueStart;
  final int _valueEnd;
  String? _value;
  Cookie? _changed;

  Cookie get _cookie => _changed ??= Cookie(_name, value);

  @override
  String get name => _changed?.name ?? _name;

  @override
  set name(String name) => _cookie.name = name;

  @override
  String get value =>
      _changed?.value ?? (_value ??= _header.substring(_valueStart, _valueEnd));

  @override
  set value(String value) => _cookie.value = value;

  @override
  DateTime? get expires => _changed?.expires;

  @override
  set expires(DateTime? expires) => _cookie.expires = expires;

  @override
  int? get maxAge => _changed?.maxAge;

  @override
  set maxAge(int? maxAge) => _cookie.maxAge = maxAge;

  @override
  String? get domain => _changed?.domain;

  @override
  set domain(String? domain) => _cookie.domain = domain;

  @override
  String? get path => _changed?.path;

  @override
  set path(String? path) => _cookie.path = path;

  @override
  bool get secure => _changed?.secure ?? false;

  @override
  set secure(bool secure) => _cookie.secure = secure;

  /// True, like the cookies dart:io makes with `Cookie(name, value)`.
  @override
  bool get httpOnly => _changed?.httpOnly ?? true;

  @override
  set httpOnly(bool httpOnly) => _cookie.httpOnly = httpOnly;

  @override
  SameSite? get sameSite => _changed?.sameSite;

  @override
  set sameSite(SameSite? sameSite) => _cookie.sameSite = sameSite;

  @override
  String toString() => _changed?.toString() ?? '$_name=$value; HttpOnly';
}
