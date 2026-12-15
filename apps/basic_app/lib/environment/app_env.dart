import 'dart:convert';

import 'package:dart_orpc/dart_orpc.dart';

const _jwtSecretKey = 'JWT_SECRET';
const _jwtIssuerKey = 'JWT_ISSUER';
const _jwtLifetimeKey = 'JWT_EXPIRES_IN_SECONDS';
const _portKey = 'PORT';
const _docsUsernameKey = 'DOCS_USERNAME';
const _docsPasswordKey = 'DOCS_PASSWORD';
const _docsRealmKey = 'DOCS_REALM';
const _otlpEndpointKey = 'OTEL_EXPORTER_OTLP_ENDPOINT';

const _defaultJwtSecret = 'basic-app-development-secret-change-me';
const _minimumJwtSecretBytes = 32;
const _shortJwtSecret = 'JWT_SECRET must be at least 32 bytes for HS256.';
const _defaultJwtIssuer = 'basic_app';
const _defaultJwtLifetime = Duration(hours: 1);
const _defaultPort = 3000;
const _defaultDocsUsername = 'admin';
const _defaultDocsPassword = 'password';
const _defaultDocsRealm = 'Basic App Docs';
const _defaultEnvFile = '.env';

final class AppEnv {
  const AppEnv._({
    required this.jwtSecret,
    required this.jwtIssuer,
    required this.jwtLifetime,
    required this.port,
    required this.docsUsername,
    required this.docsPassword,
    required this.docsRealm,
    required this.otlpEndpoint,
  });

  factory AppEnv._read(EnvReader env) => AppEnv._(
    jwtSecret: _jwtSecret(env),
    jwtIssuer: env.string(_jwtIssuerKey, fallback: _defaultJwtIssuer),
    jwtLifetime: env.duration(_jwtLifetimeKey, fallback: _defaultJwtLifetime),
    port: env.port(_portKey, fallback: _defaultPort),
    docsUsername: env.string(_docsUsernameKey, fallback: _defaultDocsUsername),
    docsPassword: env.string(_docsPasswordKey, fallback: _defaultDocsPassword),
    docsRealm: env.string(_docsRealmKey, fallback: _defaultDocsRealm),
    otlpEndpoint: env.optionalUri(_otlpEndpointKey),
  );

  factory AppEnv.load({String path = _defaultEnvFile}) =>
      AppEnv._read(EnvReader.load(path: path));

  factory AppEnv.fromMap(Map<String, String> values) =>
      AppEnv._read(EnvReader.fromMap(values));

  final String jwtSecret;
  final String jwtIssuer;
  final Duration jwtLifetime;
  final int port;
  final String docsUsername;
  final String docsPassword;
  final String docsRealm;
  final Uri? otlpEndpoint;
}

String _jwtSecret(EnvReader env) {
  final secret = env.string(_jwtSecretKey, fallback: _defaultJwtSecret);
  if (utf8.encode(secret).length < _minimumJwtSecretBytes) {
    throw StateError(_shortJwtSecret);
  }
  return secret;
}

const appEnvKey = RpcContextKey<AppEnv>('basic_app.env');

extension AppEnvRpcContext on RpcContext {
  AppEnv get env => requireBinding(appEnvKey);
}
