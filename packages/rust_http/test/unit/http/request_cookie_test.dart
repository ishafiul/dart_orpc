import 'dart:io';

import 'package:rust_http/src/http/request_cookie.dart';
import 'package:test/test.dart';

void main() {
  const header = 'a=1; session="abc"; theme=dark';

  RequestCookie session() => RequestCookie(
    'session',
    header,
    header.indexOf('"'),
    header.indexOf(';', 6),
  );

  test('reads like the cookie dart:io gives a request', () {
    final cookie = session();
    final real = Cookie('session', '"abc"');
    expect(cookie.name, real.name);
    expect(cookie.value, real.value);
    expect(cookie.httpOnly, real.httpOnly);
    expect(cookie.secure, real.secure);
    expect(cookie.expires, real.expires);
    expect(cookie.maxAge, real.maxAge);
    expect(cookie.domain, real.domain);
    expect(cookie.path, real.path);
    expect(cookie.sameSite, real.sameSite);
    expect(cookie.toString(), real.toString());
  });

  test('changes like a dart:io cookie', () {
    final cookie = session()
      ..value = 'xyz'
      ..path = '/'
      ..maxAge = 60
      ..secure = true
      ..httpOnly = false
      ..sameSite = SameSite.lax;
    final real = Cookie('session', 'xyz')
      ..path = '/'
      ..maxAge = 60
      ..secure = true
      ..httpOnly = false
      ..sameSite = SameSite.lax;
    expect(cookie.toString(), real.toString());
    expect(cookie.name, 'session');
    cookie.name = 'id';
    expect(cookie.name, 'id');
  });

  test('refuses invalid changes like a dart:io cookie', () {
    final cookie = session();
    expect(() => cookie.name = 'a b', throwsFormatException);
    expect(() => cookie.value = 'a;b', throwsFormatException);
    expect(() => cookie.path = 'a;b', throwsFormatException);
    expect(cookie.name, 'session');
    expect(cookie.value, '"abc"');
  });
}
