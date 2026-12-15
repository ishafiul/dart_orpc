import 'package:basic_app/environment/app_env.dart';
import 'package:test/test.dart';

const _secret = 'app-env-test-secret-of-32-bytes-or-more';

void main() {
  test('Given environment strings When parsed Then values are fully typed', () {
    final variables = {
      'JWT_SECRET': _secret,
      'JWT_ISSUER': 'basic_app',
      'JWT_EXPIRES_IN_SECONDS': '7200',
      'PORT': '4000',
      'DOCS_USERNAME': 'docs',
      'DOCS_PASSWORD': 'password',
      'DOCS_REALM': 'Basic App Docs',
    };
    final env = AppEnv.fromMap(variables);

    expect(env.jwtSecret, isA<String>());
    expect(env.jwtIssuer, 'basic_app');
    expect(env.jwtLifetime, const Duration(hours: 2));
    expect(env.port, 4000);
    expect(env.docsUsername, 'docs');
    expect(env.docsPassword, 'password');
    expect(env.docsRealm, 'Basic App Docs');
  });

  test('Given invalid typed values When parsed Then startup fails', () {
    final variables = {
      'JWT_SECRET': _secret,
      'JWT_ISSUER': 'basic_app',
      'JWT_EXPIRES_IN_SECONDS': 'not-a-number',
      'PORT': '70000',
      'DOCS_USERNAME': 'docs',
      'DOCS_PASSWORD': 'password',
      'DOCS_REALM': 'Basic App Docs',
    };

    expect(() => AppEnv.fromMap(variables), throwsA(isA<StateError>()));
  });

  test('Given only secrets When parsed Then developer defaults apply', () {
    final env = AppEnv.fromMap({
      'JWT_SECRET': _secret,
      'DOCS_PASSWORD': 'password',
    });

    expect(env.jwtIssuer, 'basic_app');
    expect(env.jwtLifetime, const Duration(hours: 1));
    expect(env.port, 3000);
    expect(env.docsUsername, 'admin');
    expect(env.docsRealm, 'Basic App Docs');
  });

  test('Given a JWT secret under 32 bytes When parsed Then startup fails', () {
    expect(
      () => AppEnv.fromMap({'JWT_SECRET': 'short-secret'}),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          'JWT_SECRET must be at least 32 bytes for HS256.',
        ),
      ),
    );
  });

  test('Given no JWT secret When parsed Then the development default is long enough', () {
    expect(AppEnv.fromMap(const {}).jwtSecret.length, greaterThanOrEqualTo(32));
  });
}
