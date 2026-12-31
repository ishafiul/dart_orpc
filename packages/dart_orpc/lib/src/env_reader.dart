import 'dart:io';

import 'package:dart_orpc_logger/dart_orpc_logger.dart';
import 'package:dotenv/dotenv.dart';

const _log = Logger('dart_orpc.env');
const _fileLoaded = 'env.file_loaded';
const _fileMissing = 'env.file_missing';
const _fileAttribute = 'env.file';

/// Reads configuration from the process environment and an optional `.env`
/// file, whose values take precedence.
final class EnvReader {
  EnvReader._(this._read);

  /// Reads the process environment plus [path] when it exists. A missing file
  /// is normal, such as in production, and is logged at info level.
  factory EnvReader.load({String path = '.env'}) {
    final variables = DotEnv(includePlatformEnvironment: true, quiet: true);
    if (File(path).existsSync()) {
      variables.load([path]);
      _log.debug(_fileLoaded, attributes: {_fileAttribute: path});
    } else {
      _log.info(_fileMissing, attributes: {_fileAttribute: path});
    }
    return EnvReader._((name) => variables[name]);
  }

  factory EnvReader.fromMap(Map<String, String> variables) {
    return EnvReader._((name) => variables[name]);
  }

  final String? Function(String name) _read;

  String requiredString(String name) {
    final value = _read(name)?.trim();
    if (value == null || value.isEmpty) {
      throw StateError('$name is required.');
    }
    return value;
  }

  String required(String name) => requiredString(name);

  String string(String name, {required String fallback}) {
    final value = _read(name)?.trim();
    return value == null || value.isEmpty ? fallback : value;
  }

  /// The trimmed value, or null when [name] is unset or blank.
  String? optionalString(String name) {
    final value = _read(name)?.trim();
    return value == null || value.isEmpty ? null : value;
  }

  /// `true` for `true`, `1`, `yes` or `on` and `false` for `false`, `0`, `no`
  /// or `off`, in any case; [fallback] when [name] is unset or blank.
  ///
  /// Anything else throws, so a typo can't silently flip a setting.
  bool boolean(String name, {required bool fallback}) {
    return switch (optionalString(name)?.toLowerCase()) {
      null => fallback,
      'true' || '1' || 'yes' || 'on' => true,
      'false' || '0' || 'no' || 'off' => false,
      _ => throw StateError(
        '$name must be a boolean: true or false, 1 or 0, yes or no, '
        'on or off.',
      ),
    };
  }

  /// An absolute `http` or `https` URI, or null when [name] is unset.
  Uri? optionalUri(String name) {
    final raw = _read(name)?.trim();
    if (raw == null || raw.isEmpty) {
      return null;
    }
    final uri = Uri.tryParse(raw);
    if (uri == null ||
        !uri.isAbsolute ||
        !(uri.isScheme('http') || uri.isScheme('https'))) {
      throw StateError('$name must be an absolute http or https URI.');
    }
    return uri;
  }

  int positiveInt(String name, {required int fallback}) =>
      _positiveInt(name) ?? fallback;

  /// The value of [name], or null when it is not set.
  int? _positiveInt(String name) {
    final raw = _read(name)?.trim();
    if (raw == null || raw.isEmpty) {
      return null;
    }
    final value = int.tryParse(raw);
    if (value == null || value <= 0) {
      throw StateError('$name must be a positive integer.');
    }
    return value;
  }

  /// [name] as a whole number of seconds, or [fallback] when it is not set.
  Duration duration(String name, {required Duration fallback}) {
    final seconds = _positiveInt(name);
    return seconds == null ? fallback : Duration(seconds: seconds);
  }

  int port(String name, {required int fallback}) {
    final value = positiveInt(name, fallback: fallback);
    if (value > 65535) {
      throw StateError('$name must be between 1 and 65535.');
    }
    return value;
  }
}
