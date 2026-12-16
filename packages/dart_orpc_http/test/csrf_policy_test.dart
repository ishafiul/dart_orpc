import 'package:dart_orpc_http/dart_orpc_http.dart';
import 'package:dart_orpc_http/src/middleware/cors_policy.dart';
import 'package:dart_orpc_http/src/middleware/csrf_policy.dart';
import 'package:test/test.dart';

const _multipart = 'multipart/form-data; boundary=x';

RpcHttpRequest _request({
  String method = 'POST',
  String? contentType = _multipart,
  String? site,
  String? origin,
  String? host = 'api.example:8080',
}) => RpcHttpRequest(
  method: method,
  path: '/rpc',
  headers: {
    'content-type': ?contentType,
    'sec-fetch-site': ?site,
    'origin': ?origin,
    'host': ?host,
  },
);

void main() {
  final defaults = CompiledCsrfPolicy(const RpcHttpCsrfOptions());
  final strict = CompiledCsrfPolicy(
    const RpcHttpCsrfOptions(protectAllUnsafeMethods: true),
  );

  group('Given a multipart request with Sec-Fetch-Site', () {
    for (final (site, rejected) in [
      ('cross-site', true),
      ('Cross-Site', true),
      ('same-site', true),
      ('same-origin', false),
      ('none', false),
    ]) {
      test('When the value is "$site" then it is '
          '${rejected ? 'rejected' : 'accepted'}', () {
        expect(defaults.rejects(_request(site: site)), rejected);
      });
    }

    test(
      'When Sec-Fetch-Site says same-origin then a foreign Origin is ignored',
      () {
        expect(
          defaults.rejects(
            _request(site: 'same-origin', origin: 'https://evil.example'),
          ),
          isFalse,
        );
      },
    );
  });

  group('Given a multipart request with only an Origin', () {
    for (final (origin, host, rejected) in [
      ('http://api.example:8080', 'api.example:8080', false),
      ('http://API.example:8080', 'api.example:8080', false),
      ('http://api.example:9090', 'api.example:8080', true),
      ('https://evil.example', 'api.example:8080', true),
      ('https://api.example', 'api.example', false),
      ('https://api.example', 'api.example:443', false),
      ('http://api.example', 'api.example:80', false),
      ('http://api.example', 'api.example:443', true),
      ('http://[::1]:8080', '[::1]:8080', false),
      ('http://[::1]:8080', '[::1]:9090', true),
      ('null', 'api.example:8080', true),
      ('ftp://api.example:8080', 'api.example:8080', true),
      ('not a url', 'api.example:8080', true),
      ('http://api.example:8080', 'api.example:8080/path', true),
      ('http://api.example:8080', 'user@api.example:8080', true),
      ('http://api.example:8080', 'api.example:8080?x', true),
      ('http://api.example:8080', 'api.example:8080#x', true),
      ('http://api.example:8080', r'api.example:8080\x', true),
      ('http://api.example:8080', 'api.example:port', true),
    ]) {
      test('When Origin is "$origin" and Host is "$host" then it is '
          '${rejected ? 'rejected' : 'accepted'}', () {
        expect(
          defaults.rejects(_request(origin: origin, host: host)),
          rejected,
        );
      });
    }

    test('When the Host header is missing then it is rejected', () {
      expect(
        defaults.rejects(
          _request(origin: 'http://api.example:8080', host: null),
        ),
        isTrue,
      );
    });
  });

  group('Given a request with no Sec-Fetch-Site and no Origin', () {
    test('When it is multipart then it is accepted', () {
      expect(defaults.rejects(_request()), isFalse);
      expect(strict.rejects(_request(contentType: 'text/plain')), isFalse);
    });
  });

  group('Given the default policy', () {
    test('When a cross-site GET is multipart then it is not checked', () {
      expect(
        defaults.rejects(_request(method: 'GET', site: 'cross-site')),
        isFalse,
      );
    });

    test('When a cross-site request is JSON then it is not checked', () {
      expect(
        defaults.rejects(
          _request(contentType: 'application/json', site: 'cross-site'),
        ),
        isFalse,
      );
    });

    test('When a cross-site request is text/plain then it is not checked', () {
      expect(
        defaults.rejects(
          _request(contentType: 'text/plain', site: 'cross-site'),
        ),
        isFalse,
      );
    });

    for (final method in ['PUT', 'PATCH', 'DELETE']) {
      test('When a cross-site $method is multipart then it is rejected', () {
        expect(
          defaults.rejects(_request(method: method, site: 'cross-site')),
          isTrue,
        );
      });
    }
  });

  group('Given protectAllUnsafeMethods', () {
    for (final (method, contentType) in [
      ('POST', 'text/plain'),
      ('POST', 'application/json'),
      ('POST', null),
      ('PUT', 'application/json'),
      ('PATCH', 'application/merge-patch+json'),
      ('DELETE', null),
    ]) {
      test('When a cross-site $method sends $contentType then it is '
          'rejected', () {
        expect(
          strict.rejects(
            _request(
              method: method,
              contentType: contentType,
              site: 'cross-site',
            ),
          ),
          isTrue,
        );
      });
    }

    for (final method in ['GET', 'HEAD', 'OPTIONS']) {
      test('When a cross-site $method arrives then it is not checked', () {
        expect(
          strict.rejects(_request(method: method, site: 'cross-site')),
          isFalse,
        );
      });
    }

    test('When a same-origin request arrives then it is accepted', () {
      expect(
        strict.rejects(
          _request(contentType: 'application/json', site: 'same-origin'),
        ),
        isFalse,
      );
      expect(
        strict.rejects(
          _request(
            contentType: 'application/json',
            origin: 'http://api.example:8080',
          ),
        ),
        isFalse,
      );
    });
  });

  group('Given trusted origins', () {
    const origin = 'https://app.example';
    RpcHttpRequest crossSite([String value = origin]) =>
        _request(site: 'cross-site', origin: value);

    test('When CORS allowOrigin names the origin then it is accepted', () {
      final policy = CompiledCsrfPolicy(
        const RpcHttpCsrfOptions(),
        cors: CompiledCorsPolicy(const CorsOptions(allowOrigin: origin)),
      );
      expect(policy.rejects(crossSite()), isFalse);
      expect(policy.rejects(crossSite('https://evil.example')), isTrue);
    });

    test('When CORS allowedOrigins lists the origin then it is accepted', () {
      final policy = CompiledCsrfPolicy(
        const RpcHttpCsrfOptions(),
        cors: CompiledCorsPolicy(const CorsOptions(allowedOrigins: [origin])),
      );
      expect(policy.rejects(crossSite()), isFalse);
      expect(policy.rejects(crossSite('https://evil.example')), isTrue);
    });

    test('When the CORS predicate accepts the origin then it is accepted', () {
      final asked = <String>[];
      final policy = CompiledCsrfPolicy(
        const RpcHttpCsrfOptions(),
        cors: CompiledCorsPolicy(
          CorsOptions(
            allowOriginPredicate: (value) {
              asked.add(value);
              return value.endsWith('.example') &&
                  value != 'https://evil.example';
            },
          ),
        ),
      );
      expect(policy.rejects(crossSite()), isFalse);
      expect(policy.rejects(crossSite('https://evil.example')), isTrue);
      expect(policy.rejects(_request(origin: 'null')), isTrue);
      expect(
        policy.rejects(_request(site: 'cross-site', origin: 'null')),
        isTrue,
      );
      expect(asked, isNot(contains('null')));
    });

    test('When the CSRF options list the origin then it is accepted', () {
      final policy = CompiledCsrfPolicy(
        const RpcHttpCsrfOptions(trustedOrigins: [origin]),
      );
      expect(policy.rejects(crossSite()), isFalse);
      expect(policy.rejects(crossSite('https://evil.example')), isTrue);
    });

    test('When CORS allows every origin with "*" then none is trusted', () {
      final policy = CompiledCsrfPolicy(
        const RpcHttpCsrfOptions(),
        cors: CompiledCorsPolicy(const CorsOptions()),
      );
      expect(policy.rejects(crossSite()), isTrue);
      expect(
        CompiledCorsPolicy(const CorsOptions()).trustsOrigin(origin),
        isFalse,
      );
    });

    test('When the request has no Origin then trust cannot apply', () {
      final policy = CompiledCsrfPolicy(
        const RpcHttpCsrfOptions(trustedOrigins: [origin]),
      );
      expect(policy.rejects(_request(site: 'cross-site')), isTrue);
    });
  });

  group('Given invalid trusted origins', () {
    for (final value in ['*', 'null', '', 'https://app.example/']) {
      test('When "$value" is listed then construction throws', () {
        expect(
          () => CompiledCsrfPolicy(RpcHttpCsrfOptions(trustedOrigins: [value])),
          throwsArgumentError,
        );
      });
    }
  });

  group('Given the CSRF options', () {
    test('When they are built by default then the check is on', () {
      const options = RpcHttpCsrfOptions();
      expect(options.enabled, isTrue);
      expect(options.protectAllUnsafeMethods, isFalse);
      expect(options.trustedOrigins, isEmpty);
    });

    test('When the disabled value is used then the check is off', () {
      expect(RpcHttpCsrfOptions.disabled.enabled, isFalse);
      expect(const RpcHttpServerOptions().csrf, isNull);
      expect(
        const RpcHttpServerOptions(csrf: RpcHttpCsrfOptions.disabled).csrf,
        same(RpcHttpCsrfOptions.disabled),
      );
    });
  });
}
