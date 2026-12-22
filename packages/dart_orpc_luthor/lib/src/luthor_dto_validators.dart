import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:luthor/luthor.dart';

/// A luthor schema, as luthor_generator writes them (`$TodoDtoSchema`).
typedef LuthorSchema = SchemaValidator<Map<String, Object?>?>;

/// Luthor validators for DTOs luthor_generator cannot generate, built from
/// their [DtoSchemaMetadata]: union DTOs and generic DTO instances such as
/// `CursorPage<TodoDto>`.
///
/// The metadata is what OpenAPI documents, so validation accepts exactly the
/// documented shape. DTOs luthor_generator did generate are taken from
/// [schemas] by name, so their custom validators still run when a union
/// variant or a page item refers to them.
///
/// Generated code creates one per module and validates with [validate] and
/// [validateJson]. Validators are built on first use and cached.
final class LuthorDtoValidators {
  LuthorDtoValidators(
    this.registry, {
    Map<String, LuthorSchema> schemas = const {},
  }) : _schemas = Map.unmodifiable(schemas);

  /// The metadata of every DTO the validated DTOs reach.
  final DtoSchemaRegistry registry;

  final Map<String, LuthorSchema> _schemas;
  final _built = <String, Validator<Object?>>{};

  /// Validates [json] as the DTO named [component] and decodes it with
  /// [fromJson].
  ///
  /// A union reads its discriminator first and validates the variant it
  /// names, so issues point into that variant. Throws an [ArgumentError]
  /// when [component] is not in [registry] or [schemas].
  ValidationResult<T> validate<T>(
    String component,
    Object? json, {
    required T Function(Map<String, Object?> json) fromJson,
  }) {
    final union = registry[component]?.union;
    if (union == null) {
      return _schema(component).validateSchema(json, fromJson: fromJson);
    }
    if (json is! Map<String, Object?>) {
      return ValidationFailure(
        input: json,
        issues: const [
          ValidationIssue(
            code: IssueCode.invalidType,
            message: 'value must be an object',
          ),
        ],
      );
    }
    final key = union.discriminator;
    final value = json[key];
    final variant = union.variants
        .where((variant) => variant.value == value)
        .firstOrNull;
    if (variant == null) {
      final allowed = [for (final variant in union.variants) variant.value];
      return ValidationFailure(
        input: json,
        issues: [
          if (value == null)
            ValidationIssue(
              code: IssueCode.required,
              message: '$key is required',
              path: [key],
              fieldName: key,
            )
          else
            ValidationIssue(
              code: IssueCode.notOneOf,
              message: '$key must be one of: ${allowed.join(', ')}',
              path: [key],
              params: {'allowed': allowed},
              fieldName: key,
            ),
        ],
      );
    }
    return _schema(variant.component).validateSchema(json, fromJson: fromJson);
  }

  /// Validates [json] as the DTO named [component] without decoding it, as
  /// output validation does.
  ValidationResult<Object?> validateJson(String component, Object? json) =>
      validate<Object?>(component, json, fromJson: (json) => json);

  LuthorSchema _schema(String component) {
    if (_schemas[component] case final schema?) return schema;
    final validator = _component(component);
    if (validator is LuthorSchema) return validator;
    throw ArgumentError.value(
      component,
      'component',
      'is a union nested in another union',
    );
  }

  /// The validator of the DTO named [component], which accepts `null`.
  Validator<Object?> _component(String component) {
    if (_schemas[component] case final schema?) return schema;
    if (_built[component] case final built?) return built;
    final metadata = registry[component];
    if (metadata == null) {
      throw ArgumentError.value(
        component,
        'component',
        'has no DTO schema metadata or luthor schema',
      );
    }
    return _built[component] = switch (metadata.union) {
      // Nested unions cannot dispatch on the discriminator: luthor has no
      // such validator. Each variant requires its own discriminator value,
      // so exactly one option can pass.
      final union? => l.union([
        for (final variant in union.variants)
          forwardRef(() => _schema(variant.component).required()),
      ]),
      null => _object(metadata),
    };
  }

  LuthorSchema _object(DtoSchemaMetadata metadata) {
    final schema = l.schema({
      for (final field in metadata.fields)
        field.wireName: _field(
          field.type,
          field.constraints,
          required: field.required && !field.nullable,
        ),
    });
    return switch (metadata.unknownKeys) {
      DtoUnknownKeys.strip => schema.strip(),
      DtoUnknownKeys.passthrough => schema.passthrough(),
      DtoUnknownKeys.strict => schema.strict(),
    };
  }

  ValidatorReference<Object?> _field(
    DtoFieldType type,
    DtoFieldConstraints constraints, {
    required bool required,
  }) {
    switch (type) {
      case DtoStringType():
        final string = _string(constraints);
        return required ? string.required() : string;
      case DtoIntegerType():
        var integer = l.int();
        if (constraints.min case final min?) integer = integer.min(min.ceil());
        if (constraints.max case final max?) integer = integer.max(max.floor());
        return required ? integer.required() : integer;
      case DtoNumberType():
        var number = l.num();
        if (constraints.min case final min?) number = number.min(min);
        if (constraints.max case final max?) number = number.max(max);
        return required ? number.required() : number;
      case DtoBooleanType():
        return required ? l.bool().required() : l.bool();
      case DtoAnyType():
        return l.any();
      case final DtoFileType file:
        final validator = _file(file);
        return required ? validator.required() : validator;
      case DtoEnumType(:final values):
        final oneOf = l.oneOf(values);
        return required ? oneOf.required() : oneOf;
      case DtoObjectType(:final component):
        return forwardRef(() {
          final validator = _component(component);
          return switch (validator) {
            LuthorSchema() when required => validator.required(),
            UnionValidator<Object?>() when required => validator.required(),
            _ => validator,
          };
        });
      case DtoListType(:final element, :final elementNullable):
        var list = l.list(
          _field(
            element,
            const DtoFieldConstraints(),
            required: !elementNullable,
          ),
        );
        list = _sized(list, constraints);
        return required ? list.required() : list;
      case DtoMapType(:final value, :final valueNullable):
        final map = l.map<String, Object?>(
          valueValidator: _field(
            value,
            const DtoFieldConstraints(),
            required: !valueNullable,
          ),
        );
        return required ? map.required() : map;
    }
  }

  /// A validator for an `RpcFile` that multipart decoding placed in the
  /// input, within [type]'s size and media type limits.
  AnyValidator<Object?> _file(DtoFileType type) {
    var file = l.any().custom(
      (value) => value is RpcFile,
      messageBuilder: (issue) =>
          '${issue.fieldName ?? 'value'} must be an uploaded file',
    );
    if (type.maxBytes case final maxBytes?) {
      file = file.custom(
        (value) => value is! RpcFile || value.length <= maxBytes,
        messageBuilder: (issue) =>
            '${issue.fieldName ?? 'value'} must be at most $maxBytes bytes',
      );
    }
    if (type.contentTypes.isNotEmpty) {
      file = file.custom(
        (value) => value is! RpcFile || type.accepts(value.contentType),
        messageBuilder: (issue) =>
            '${issue.fieldName ?? 'value'} must be one of '
            '${type.contentTypes.join(', ')}',
      );
    }
    return file;
  }

  StringValidator<String?> _string(DtoFieldConstraints constraints) {
    var string = l.string();
    if (constraints.length case final length?) string = string.length(length);
    if (constraints.min case final min?) string = string.min(min.ceil());
    if (constraints.max case final max?) string = string.max(max.floor());
    if (constraints.pattern case final pattern?) {
      string = string.regex(RegExp(pattern));
    }
    if (constraints.startsWith case final text?) {
      string = string.startsWith(text);
    }
    if (constraints.endsWith case final text?) string = string.endsWith(text);
    if (constraints.contains case final text?) string = string.contains(text);
    final schemes = constraints.allowedSchemes.isEmpty
        ? null
        : constraints.allowedSchemes;
    return switch (constraints.format) {
      DtoStringFormat.email => string.email(),
      DtoStringFormat.dateTime => string.dateTime(),
      DtoStringFormat.uri => string.uri(allowedSchemes: schemes),
      DtoStringFormat.url => string.url(allowedSchemes: schemes),
      DtoStringFormat.uuid => string.uuid(),
      DtoStringFormat.ip => string.ip(),
      DtoStringFormat.ipv4 => string.ip(version: IpVersion.v4),
      DtoStringFormat.ipv6 => string.ip(version: IpVersion.v6),
      DtoStringFormat.cuid => string.cuid(),
      DtoStringFormat.cuid2 => string.cuid2(),
      DtoStringFormat.emoji => string.emoji(),
      // JSON cannot carry file content, so no string is any.
      DtoStringFormat.binary => string.custom((_) => false),
      null => string,
    };
  }

  /// [list] with the size limits of [constraints], which luthor's list
  /// validator has no modifiers for.
  ListValidator<Object?, List<Object?>?> _sized(
    ListValidator<Object?, List<Object?>?> list,
    DtoFieldConstraints constraints,
  ) {
    final min = constraints.length ?? constraints.min;
    final max = constraints.length ?? constraints.max;
    if (min != null) {
      list = list.custom(
        (items) => items.length >= min,
        messageBuilder: (issue) =>
            '${issue.fieldName ?? 'value'} must have at least $min items',
      );
    }
    if (max != null) {
      list = list.custom(
        (items) => items.length <= max,
        messageBuilder: (issue) =>
            '${issue.fieldName ?? 'value'} must have at most $max items',
      );
    }
    return list;
  }
}
