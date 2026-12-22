import 'package:dart_orpc_core/dart_orpc_core.dart';

import 'json_schema.dart';

final class OpenApiServer {
  const OpenApiServer({required this.url, this.description});

  final String url;
  final String? description;

  JsonObject toJson() {
    final json = <String, Object?>{'url': url};
    if (description != null && description!.isNotEmpty) {
      json['description'] = description;
    }
    return json;
  }
}

final class OpenApiDocumentOptions {
  const OpenApiDocumentOptions({
    this.title,
    this.version = '1.0.0',
    this.description,
    this.servers = const [],
    this.strictSchemas = false,
  });

  final String? title;
  final String version;
  final String? description;
  final List<OpenApiServer> servers;

  /// Whether building the document throws an [ArgumentError] for a type
  /// that has no schema, such as a DTO without `@luthor`, instead of
  /// describing it as an open object. See [JsonSchemaGenerator.strict].
  final bool strictSchemas;
}

JsonObject createOpenApiDocument({
  required String title,
  String version = '1.0.0',
  String? description,
  Iterable<OpenApiServer> servers = const [],
  required ProcedureMetadataRegistry procedures,
  DtoSchemaRegistry? schemas,
  bool strictSchemas = false,
}) {
  final generator = JsonSchemaGenerator(
    schemas ?? DtoSchemaRegistry(const []),
    style: JsonSchemaStyle.openApiComponent,
    strict: strictSchemas,
  );
  final paths = _buildPaths(procedures, generator);
  final componentSchemas = _buildComponentSchemas(generator);
  final serverList = servers.toList(growable: false);
  final securitySchemes = _buildSecuritySchemes(procedures);

  final info = <String, Object?>{'title': title, 'version': version};
  if (description != null && description.isNotEmpty) {
    info['description'] = description;
  }

  final document = <String, Object?>{
    'openapi': '3.0.3',
    'info': info,
    'paths': paths,
    'components': {
      'schemas': componentSchemas,
      if (securitySchemes.isNotEmpty) 'securitySchemes': securitySchemes,
    },
  };

  if (serverList.isNotEmpty) {
    document['servers'] = [for (final server in serverList) server.toJson()];
  }

  return document;
}

/// Scalar's script. It runs on the API's origin, so it is one version, and the
/// browser refuses it unless it has [_scalarIntegrity].
///
/// To update it, change the version and set the hash to the output of
/// `curl -s <url> | openssl dgst -sha384 -binary | base64`. Use the file from
/// the npm package: jsDelivr makes a `.min.js` itself, and its bytes can change.
const _scalarScript =
    'https://cdn.jsdelivr.net/npm/@scalar/api-reference@1.89.0'
    '/dist/browser/standalone.js';
const _scalarIntegrity =
    'sha384-xe2T/vWpnA8/GyHv6E94/qAF/Ajwj9UzVI2Q5fRon0voFzu5RRIIc+3+XDsFp5zB';

String createScalarHtml({
  required String title,
  String openApiPath = '/openapi.json',
}) {
  final escapedTitle = _escapeHtmlText(title);
  final escapedPath = _escapeHtmlAttribute(openApiPath);

  return '''
<!doctype html>
<html lang="en">
  <head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>$escapedTitle</title>
    <style>
      body {
        margin: 0;
        background: #f7f4ec;
      }
    </style>
  </head>
  <body>
    <script
      id="api-reference"
      data-url="$escapedPath"
      data-layout="modern"
      data-theme="default"
    ></script>
    <script
      src="$_scalarScript"
      integrity="$_scalarIntegrity"
      crossorigin="anonymous"
    ></script>
  </body>
</html>
''';
}

JsonObject _buildPaths(
  ProcedureMetadataRegistry procedures,
  JsonSchemaGenerator schemas,
) {
  final restProcedures = procedures.procedures
      .where((procedure) => procedure.path != null)
      .toList(growable: false);
  final templates = {
    for (final procedure in restProcedures)
      procedure: RestRouteTemplate.parse(
        procedure.path!.path,
        context: 'procedure "${procedure.rpcMethod}"',
      ),
  };
  _checkPathKeys(templates);
  final openApiPaths = {
    for (final MapEntry(key: procedure, value: template) in templates.entries)
      procedure: template.openApiPath,
  };
  restProcedures.sort((left, right) {
    final leftPath = openApiPaths[left]!;
    final rightPath = openApiPaths[right]!;
    final pathCompare = leftPath.compareTo(rightPath);
    if (pathCompare != 0) {
      return pathCompare;
    }

    return left.path!.method.compareTo(right.path!.method);
  });

  final paths = <String, Object?>{};

  for (final procedure in restProcedures) {
    final path = openApiPaths[procedure]!;
    final pathItem = paths.putIfAbsent(
      path,
      () => <String, Object?>{},
    ) as Map<String, Object?>;
    pathItem[procedure.path!.method.toLowerCase()] = _buildOperation(
      procedure,
      schemas,
    );
  }

  // Unary procedures without a REST mapping are reachable at
  // `POST /rpc/{method}`. Streams without one have no HTTP endpoint.
  for (final procedure in procedures.procedures) {
    if (procedure.path == null && procedure.kind == RpcProcedureKind.unary) {
      paths['/rpc/${procedure.rpcMethod}'] = {
        'post': _buildRpcOperation(procedure, schemas),
      };
    }
  }

  final sortedPaths = paths.keys.toList(growable: false)..sort();
  return {for (final path in sortedPaths) path: paths[path]};
}

/// Throws an [ArgumentError] when two REST procedures would share an OpenAPI
/// path key in a way the document cannot express.
///
/// Routes with the same shape match the same requests, so OpenAPI must list
/// them under one path key, and that key names each parameter once: routes
/// that name a parameter differently, such as `GET /items/:id` and
/// `POST /items/:itemId`, would give two keys OpenAPI 3 treats as the same
/// path. Two procedures with one method on one shape are a duplicate route.
void _checkPathKeys(Map<ProcedureMetadata, RestRouteTemplate> templates) {
  final byShape = <String, (ProcedureMetadata, RestRouteTemplate)>{};
  final operations = <String, ProcedureMetadata>{};
  for (final MapEntry(key: procedure, value: template) in templates.entries) {
    final method = procedure.path!.method.toUpperCase();
    if (operations['$method ${template.shape}'] case final other?) {
      throw ArgumentError(
        'Procedures "${other.rpcMethod}" and "${procedure.rpcMethod}" both '
        'map $method ${template.shape}. Give one of them another route.',
      );
    }
    operations['$method ${template.shape}'] = procedure;

    final (first, firstTemplate) = byShape.putIfAbsent(
      template.shape,
      () => (procedure, template),
    );
    if (firstTemplate.openApiPath != template.openApiPath) {
      throw ArgumentError(
        'Procedures "${first.rpcMethod}" (${firstTemplate.template}) and '
        '"${procedure.rpcMethod}" (${template.template}) map the same path '
        'with different parameter names, which OpenAPI documents as one '
        'path. Use the same names: ${firstTemplate.openApiPath}.',
      );
    }
  }
}

JsonObject _buildOperation(
  ProcedureMetadata procedure,
  JsonSchemaGenerator schemas,
) {
  final isSse = procedure.path?.responseKind == RestResponseKind.sse;
  final parameters = procedure.parameters
      .where(
        (parameter) =>
            parameter.source == ProcedureParameterSourceKind.path ||
            parameter.source == ProcedureParameterSourceKind.query ||
            parameter.source == ProcedureParameterSourceKind.header,
      )
      .map((parameter) => _buildParameter(parameter, procedure, schemas))
      .toList();

  final bodyParameter = procedure.parameters
      .where(
        (parameter) => parameter.source == ProcedureParameterSourceKind.body,
      )
      .firstOrNull;
  final successStatus =
      procedure.path?.statusCode ??
      (procedure.outputTypeCode == 'void' ? 204 : 200);
  final noContent =
      procedure.outputTypeCode == 'void' ||
      successStatus == 204 ||
      successStatus == 304;
  final responseHeaders = procedure.path?.headers ?? const <String, String>{};
  final operation = <String, Object?>{
    'operationId': procedure.rpcMethod,
    'tags': procedure.tags.isNotEmpty
        ? procedure.tags
        : [procedure.controllerNamespace],
    'responses': {
      '$successStatus': {
        'description': noContent
            ? 'Successful response with no content.'
            : 'Successful response.',
        if (responseHeaders.isNotEmpty)
          'headers': {
            for (final entry in responseHeaders.entries)
              entry.key: {
                'schema': {'type': 'string'},
                'example': entry.value,
              },
          },
        if (!noContent)
          'content': {
            if (isSse)
              'text/event-stream': {
                'schema': {'type': 'string'},
              }
            else
              'application/json': {
                'schema': schemas.type(procedure.outputTypeCode),
                'examples': ?_examples(procedure, (example) => example.output),
              },
          },
      },
      ..._errorResponses(
        procedure,
        hasBody: bodyParameter != null,
        multipart:
            bodyParameter != null &&
            _isMultipartInput(
              schemas.schemas[_nonNullableTypeCode(bodyParameter.typeCode)],
              schemas,
            ),
      ),
    },
  };

  if (isSse) {
    operation['x-dart-orpc-stream'] = {
      'kind': 'server-stream',
      'eventSchema': schemas.type(procedure.outputTypeCode),
      'eventExamples': ?_examples(procedure, (example) => example.output),
      'terminalEvents': {
        'complete': 'dart-orpc-complete',
        'error': 'dart-orpc-error',
      },
      'resumeCursor': ?procedure.resumeCursorKey,
    };
    if (procedure.resumeCursorKey case final cursorKey?) {
      parameters.add({
        'name': 'Last-Event-ID',
        'in': 'header',
        'required': false,
        'description':
            'The `$cursorKey` of the last event received. The stream '
            'resumes after it; every event carries its cursor as the SSE id.',
        'schema': {'type': 'string'},
      });
    }
  }

  _describeOperation(operation, procedure);

  if (parameters.isNotEmpty) {
    operation['parameters'] = parameters;
  }

  if (bodyParameter != null) {
    final requestBodySchema = _requestBodySchema(
      procedure,
      bodyParameter,
      schemas,
    );
    operation['requestBody'] = {
      'required': _isRequestBodyRequired(
        bodyParameter: bodyParameter,
        schema: requestBodySchema,
      ),
      'content': _requestContent(
        requestBodySchema,
        schemas.schemas[_nonNullableTypeCode(bodyParameter.typeCode)],
        schemas,
        examples: _examples(
          procedure,
          (example) => _bodyExample(example.input, procedure.parameters),
        ),
      ),
    };
  }

  return operation;
}

/// The operation for `POST /rpc/{method}`: the body is the input itself,
/// and the answer is the RPC envelope, `{"data": ...}`.
JsonObject _buildRpcOperation(
  ProcedureMetadata procedure,
  JsonSchemaGenerator schemas,
) {
  final headerParameters = [
    for (final parameter in procedure.parameters)
      if (parameter.source == ProcedureParameterSourceKind.header) parameter,
  ];
  final operation = <String, Object?>{
    'operationId': procedure.rpcMethod,
    'tags': procedure.tags.isNotEmpty
        ? procedure.tags
        : [procedure.controllerNamespace],
    'responses': {
      '200': {
        'description': 'Successful response.',
        'content': {
          'application/json': {
            'schema': {
              'type': 'object',
              'required': ['data'],
              'properties': {
                'data': procedure.outputTypeCode == 'void'
                    ? {
                        'description':
                            'Always null: the procedure returns nothing.',
                      }
                    : schemas.type(procedure.outputTypeCode),
              },
            },
            'examples': ?_examples(
              procedure,
              (example) => switch (example.output) {
                final output? => {'data': output},
                null => null,
              },
            ),
          },
        },
      },
      ..._errorResponses(
        procedure,
        hasBody: procedure.inputTypeCode != null,
        multipart:
            procedure.inputTypeCode != null &&
            _isMultipartInput(
              schemas.schemas[_nonNullableTypeCode(procedure.inputTypeCode!)],
              schemas,
            ),
      ),
    },
  };
  _describeOperation(operation, procedure);
  if (headerParameters.isNotEmpty) {
    operation['parameters'] = [
      for (final parameter in headerParameters)
        _buildParameter(parameter, procedure, schemas),
    ];
  }

  final inputTypeCode = procedure.inputTypeCode;
  if (inputTypeCode != null) {
    final inputName = _nonNullableTypeCode(inputTypeCode);
    final inputSchema = schemas.schemas[inputName];
    // Header-bound fields come from headers, which override the body.
    final schema =
        inputSchema != null &&
            inputSchema.union == null &&
            headerParameters.isNotEmpty
        ? _withoutObjectProperties(schemas.dto(inputName), [
            for (final parameter in headerParameters) parameter.parameterName,
          ])
        : schemas.type(inputTypeCode);
    operation['requestBody'] = {
      // An empty body means no input, which only a nullable input accepts.
      'required': !_isNullableTypeCode(inputTypeCode),
      'content': _requestContent(
        schema,
        inputSchema,
        schemas,
        examples: _examples(
          procedure,
          (example) => _bodyExample(example.input, headerParameters),
        ),
      ),
    };
  }
  return operation;
}

/// The request content for an input of [schema]: JSON, or multipart form
/// data when [input] has file fields, as `RpcMultipart` encodes them.
///
/// Only JSON takes the [examples]: an example cannot hold a file.
JsonObject _requestContent(
  JsonObject schema,
  DtoSchemaMetadata? input,
  JsonSchemaGenerator schemas, {
  JsonObject? examples,
}) {
  final registry = schemas.schemas;
  if (input == null || !registry.holdsFiles(input)) {
    return {
      'application/json': {'schema': schema, 'examples': ?examples},
    };
  }
  final properties = <String, Object?>{
    RpcMultipart.jsonPartName: _jsonPartSchema(
      schema.containsKey(r'$ref') ? schemas.dto(input.name) : schema,
      input,
    ),
  };
  final required = <String>[RpcMultipart.jsonPartName];
  final encoding = <String, Object?>{
    RpcMultipart.jsonPartName: {'contentType': 'application/json'},
  };
  final variableParts = <String>[];
  for (final field in input.fields) {
    final pointer =
        '/${field.wireName.replaceAll('~', '~0').replaceAll('/', '~1')}';
    switch (field.type) {
      case final DtoFileType file:
        properties[pointer] = {'type': 'string', 'format': 'binary'};
        if (field.required && !field.nullable) required.add(pointer);
        if (file.contentTypes.isNotEmpty) {
          encoding[pointer] = {'contentType': file.contentTypes.join(', ')};
        }
      case DtoListType(element: DtoFileType()):
        variableParts.add('`$pointer/0`, `$pointer/1`, ...');
      case final type when registry.typeHoldsFiles(type):
        variableParts.add('`$pointer/...`');
      default:
    }
  }
  return {
    RpcMultipart.mediaType: {
      'schema': {
        'type': 'object',
        'required': required,
        'properties': properties,
        if (variableParts.isNotEmpty) ...{
          'additionalProperties': {'type': 'string', 'format': 'binary'},
          'description':
              'Each file is a part named by its JSON Pointer in the input; '
              'nested files use ${variableParts.join(', ')}.',
        },
      },
      'encoding': encoding,
    },
  };
}

/// [schema], the input's object schema, as the `json` part carries it: each
/// top-level file is `null` there, in place of its own part.
JsonObject _jsonPartSchema(JsonObject schema, DtoSchemaMetadata input) {
  final properties = schema['properties'];
  if (properties is! Map<String, Object?>) return schema;
  return {
    ...schema,
    'description': 'The input as JSON, with null in place of each file.',
    'properties': {
      for (final MapEntry(:key, :value) in properties.entries)
        key:
            input.fields.any(
              (field) => field.wireName == key && field.type is DtoFileType,
            )
            ? {
                'nullable': true,
                'enum': [null],
                'description':
                    'Always null: the file is the '
                    '`/${key.replaceAll('~', '~0').replaceAll('/', '~1')}` part.',
              }
            : value,
    },
  };
}

/// Whether [input] is sent as multipart form data: the test
/// [_requestContent] uses, so documented errors and content agree.
bool _isMultipartInput(DtoSchemaMetadata? input, JsonSchemaGenerator schemas) =>
    input != null && schemas.schemas.holdsFiles(input);

/// Adds [procedure]'s summary, description, deprecation and security
/// requirements to [operation].
void _describeOperation(JsonObject operation, ProcedureMetadata procedure) {
  if (procedure.summary case final summary? when summary.isNotEmpty) {
    operation['summary'] = summary;
  }
  final description = [
    ?procedure.description,
    // OpenAPI marks an operation as deprecated but has no field for why.
    if (procedure.deprecation case final reason? when reason.isNotEmpty)
      'Deprecated: $reason',
  ].where((text) => text.isNotEmpty).join('\n\n');
  if (description.isNotEmpty) operation['description'] = description;
  if (procedure.deprecation != null) operation['deprecated'] = true;
  if (procedure.securityRequirements.isNotEmpty) {
    operation['security'] = _securityAlternatives(
      procedure.securityRequirements,
    );
  }
}

/// The combinations of credentials a call may carry: every required scheme,
/// with each subset of the optional ones. OpenAPI has no optional scheme, only
/// alternatives, where `{}` is an anonymous call.
List<JsonObject> _securityAlternatives(
  List<ProcedureSecurityRequirement> requirements,
) {
  var alternatives = <JsonObject>[{}];
  for (final requirement in requirements) {
    alternatives = [
      for (final alternative in alternatives) ...[
        {...alternative, requirement.schemeName: <String>[]},
        if (requirement.optional) alternative,
      ],
    ];
  }
  return alternatives;
}

/// The OpenAPI `examples` of [procedure] whose value, as [valueOf] reads it,
/// is not `null`, by name; `null` when there are none.
JsonObject? _examples(
  ProcedureMetadata procedure,
  Object? Function(ProcedureExampleMetadata example) valueOf,
) {
  final examples = <String, Object?>{
    for (final example in procedure.examples)
      if (valueOf(example) case final value?)
        example.name: {'summary': ?example.summary, 'value': value},
  };
  return examples.isEmpty ? null : examples;
}

/// The part of an example's [input] the request body carries: all but the
/// fields sent as [parameters].
Object? _bodyExample(
  Object? input,
  Iterable<ProcedureParameterMetadata> parameters,
) {
  if (input is! Map<String, Object?>) return input;
  final elsewhere = {
    for (final parameter in parameters)
      if (parameter.source != ProcedureParameterSourceKind.body)
        parameter.parameterName,
  };
  return {
    for (final MapEntry(:key, :value) in input.entries)
      if (!elsewhere.contains(key)) key: value,
  };
}

/// The error responses of [procedure], one per status: the errors it
/// declares in `RpcMethod.errors` and those the framework raises for it.
///
/// Every procedure can fail with `INTERNAL_ERROR`; one with input or
/// parameters with `BAD_REQUEST`; one with guards or security with
/// `UNAUTHORIZED` and `FORBIDDEN`; and one with a request body
/// ([hasBody]) with `PAYLOAD_TOO_LARGE` and `UNSUPPORTED_MEDIA_TYPE`; one
/// with a multipart body ([multipart]) with `FORBIDDEN`, which the server's
/// CSRF check answers to cross-site browser uploads. Errors any call can
/// meet, such as `RESOURCE_EXHAUSTED` from rate limiting, are the `default`
/// response.
JsonObject _errorResponses(
  ProcedureMetadata procedure, {
  required bool hasBody,
  bool multipart = false,
}) {
  final hasGuards =
      procedure.guardTypes.isNotEmpty ||
      procedure.securityRequirements.isNotEmpty;
  final errors = <String, ProcedureErrorMetadata>{
    for (final code in [
      if (procedure.inputTypeCode != null || procedure.parameters.isNotEmpty)
        RpcErrorCode.badRequest,
      if (hasGuards) ...[RpcErrorCode.unauthorized, RpcErrorCode.forbidden],
      if (hasBody) ...[
        RpcErrorCode.payloadTooLarge,
        RpcErrorCode.unsupportedMediaType,
      ],
      if (multipart) RpcErrorCode.forbidden,
      RpcErrorCode.internalError,
    ])
      code.wireName: ProcedureErrorMetadata(code),
  };
  for (final error in procedure.errors) {
    errors[error.code.wireName] = error;
  }
  final byStatus = <int, List<ProcedureErrorMetadata>>{};
  for (final error in errors.values) {
    byStatus.putIfAbsent(error.code.statusCode, () => []).add(error);
  }
  final statuses = byStatus.keys.toList()..sort();
  return {
    for (final status in statuses)
      '$status': {
        'description': [
          for (final error in byStatus[status]!) error.code.wireName,
        ].join(', '),
        'content': {
          'application/json': {'schema': _errorSchema(byStatus[status]!)},
        },
      },
    'default': {
      'description': _defaultErrorDescription,
      'content': {
        'application/json': {'schema': _schemaRef('RpcErrorResponse')},
      },
    },
  };
}

/// The envelope schema of [errors], which share a status: the shared
/// `RpcErrorResponse`, or each typed error's envelope with its details.
JsonObject _errorSchema(List<ProcedureErrorMetadata> errors) {
  final typed = [
    for (final error in errors)
      if (error.detailsTypeCode != null) error,
  ];
  if (typed.isEmpty) return _schemaRef('RpcErrorResponse');
  final schemas = [
    if (typed.length < errors.length) _schemaRef('RpcErrorResponse'),
    for (final error in typed) _typedErrorSchema(error),
  ];
  return schemas.length == 1 ? schemas.single : {'anyOf': schemas};
}

/// The envelope of [error], whose `details` are its `@RpcError` DTO.
JsonObject _typedErrorSchema(ProcedureErrorMetadata error) => {
  'allOf': [
    _schemaRef('RpcErrorResponse'),
    {
      'type': 'object',
      'properties': {
        'error': {
          'type': 'object',
          'required': ['details'],
          'properties': {
            'code': {
              'type': 'string',
              'enum': [error.code.wireName],
            },
            if (error.message case final message?)
              'message': {'type': 'string', 'example': message},
            'details': _schemaRef(error.detailsTypeCode!),
          },
        },
      },
    },
  ],
};

JsonObject _buildSecuritySchemes(ProcedureMetadataRegistry procedures) {
  final requirements = <String, ProcedureSecurityRequirement>{
    for (final procedure in procedures.procedures)
      for (final requirement in procedure.securityRequirements)
        requirement.schemeName: requirement,
  };
  final schemeNames = requirements.keys.toList()..sort();

  return {
    for (final schemeName in schemeNames)
      if (requirements[schemeName]!.apiKeyHeader case final header?)
        schemeName: {'type': 'apiKey', 'in': 'header', 'name': header}
      else if (schemeName == 'bearerAuth')
        schemeName: {'type': 'http', 'scheme': 'bearer', 'bearerFormat': 'JWT'},
  };
}

JsonObject _buildParameter(
  ProcedureParameterMetadata parameter,
  ProcedureMetadata procedure,
  JsonSchemaGenerator schemas,
) {
  final location = switch (parameter.source) {
    ProcedureParameterSourceKind.path => 'path',
    ProcedureParameterSourceKind.query => 'query',
    ProcedureParameterSourceKind.header => 'header',
    ProcedureParameterSourceKind.rpcInput => 'query',
    ProcedureParameterSourceKind.body => 'query',
  };

  return <String, Object?>{
    'name': parameter.wireName,
    'in': location,
    'required': parameter.required,
    'schema': schemas.parameter(parameter),
    'examples': ?_examples(
      procedure,
      (example) => switch (example.input) {
        final Map<String, Object?> input => input[parameter.parameterName],
        _ => null,
      },
    ),
    'x-rpc-parameter': parameter.parameterName,
    'x-rpc-method': procedure.rpcMethod,
  };
}

/// The `default` response: errors any request can meet, including those the
/// server answers before reaching an operation.
const _defaultErrorDescription =
    'Error response. A path the server does not serve answers 404 '
    '`NOT_FOUND`, and a path asked with a method it does not accept answers '
    '405 `METHOD_NOT_ALLOWED` with an `Allow` header listing the methods it '
    'does.';

/// `error.code`: the built-in codes with their statuses, which a procedure's
/// declared application codes extend.
final _errorCodeDescription =
    'Machine-readable error code. Built-in codes: '
    '${[for (final code in RpcErrorCode.builtIn) '`${code.wireName}` (${code.statusCode})'].join(', ')}. '
    'Procedures may declare application codes as well; a client that does '
    'not know a code should fall back to the HTTP status.';

/// `error.details.issues`: the framework's validation issues, in order.
const _validationIssuesSchema = <String, Object?>{
  'type': 'array',
  'description':
      'Validation issues for input that failed validation or REST decoding, '
      'in order. Present only on those errors.',
  'items': {
    'type': 'object',
    'required': ['path', 'code', 'message'],
    'properties': {
      'path': {
        'type': 'array',
        'description':
            'Where the issue is: object keys and list indexes. Empty for the '
            'whole value. Each key is one segment, even if it contains a dot.',
        'items': {
          'oneOf': [
            {'type': 'string'},
            {'type': 'integer', 'minimum': 0},
          ],
        },
      },
      'code': {
        'type': 'string',
        'description':
            'Machine-readable issue code, such as `required`, `invalidType` '
            'or `tooShort`. New codes can appear; fall back to `message`.',
      },
      'message': {
        'type': 'string',
        'description': 'Human-readable description of the issue.',
      },
    },
  },
};

JsonObject _buildComponentSchemas(JsonSchemaGenerator generator) {
  final componentSchemas = <String, Object?>{
    'RpcErrorBody': {
      'type': 'object',
      'required': ['code', 'message'],
      'properties': {
        'code': {'type': 'string', 'description': _errorCodeDescription},
        'message': {'type': 'string'},
        'details': {
          'type': 'object',
          'additionalProperties': true,
          'description':
              'Optional structured context for the error. Omitted when '
              'there is none. The `issues` key is reserved for framework '
              'validation issues.',
          'properties': {'issues': _validationIssuesSchema},
        },
      },
    },
    'RpcErrorResponse': {
      'type': 'object',
      'required': ['error'],
      'properties': {'error': _schemaRef('RpcErrorBody')},
    },
  };

  final sortedNames = generator.schemas.names.toList(growable: false)..sort();
  for (final name in sortedNames) {
    componentSchemas[name] = generator.dto(name);
  }

  return componentSchemas;
}

JsonObject _requestBodySchema(
  ProcedureMetadata procedure,
  ProcedureParameterMetadata bodyParameter,
  JsonSchemaGenerator schemas,
) {
  final externalDtoFields = procedure.parameters
      .where(
        (parameter) => parameter.source != ProcedureParameterSourceKind.body,
      )
      .map((parameter) => parameter.parameterName)
      .toList(growable: false);
  final schema = schemas.schemas[_nonNullableTypeCode(bodyParameter.typeCode)];

  if (schema == null ||
      schema.union != null ||
      procedure.inputTypeCode == null ||
      _nonNullableTypeCode(bodyParameter.typeCode) !=
          _nonNullableTypeCode(procedure.inputTypeCode!) ||
      externalDtoFields.isEmpty) {
    return schemas.type(bodyParameter.typeCode);
  }

  return _withoutObjectProperties(schemas.dto(schema.name), externalDtoFields);
}

JsonObject _schemaRef(String componentName) {
  return {'\$ref': '#/components/schemas/$componentName'};
}

bool _isRequestBodyRequired({
  required ProcedureParameterMetadata bodyParameter,
  required JsonObject schema,
}) {
  if (_isNullableTypeCode(bodyParameter.typeCode)) {
    return false;
  }

  final requiredFields = schema['required'] is List<Object?>
      ? (schema['required'] as List<Object?>).whereType<String>().toList()
      : const <String>[];

  if (schema['type'] == 'object') {
    return requiredFields.isNotEmpty;
  }

  return true;
}

JsonObject _withoutObjectProperties(
  JsonObject schema,
  List<String> propertyNames,
) {
  final propertyNameSet = propertyNames.toSet();
  if (schema['type'] != 'object') {
    return schema;
  }

  final stripped = Map<String, Object?>.from(schema);
  final properties = stripped['properties'] is Map<String, Object?>
      ? Map<String, Object?>.from(
          stripped['properties'] as Map<String, Object?>,
        )
      : <String, Object?>{};
  for (final propertyName in propertyNameSet) {
    properties.remove(propertyName);
  }
  stripped['properties'] = properties;

  final requiredValues = stripped['required'] is List<Object?>
      ? List<Object?>.from(stripped['required'] as List<Object?>)
      : <Object?>[];
  final required = requiredValues
      .whereType<String>()
      .where((propertyName) => !propertyNameSet.contains(propertyName))
      .toList(growable: false);
  if (required.isNotEmpty) {
    stripped['required'] = required;
  } else {
    stripped.remove('required');
  }

  return stripped;
}

String _nonNullableTypeCode(String typeCode) {
  if (typeCode.endsWith('?')) {
    return typeCode.substring(0, typeCode.length - 1);
  }

  return typeCode;
}

bool _isNullableTypeCode(String typeCode) => typeCode.endsWith('?');

String _escapeHtmlText(String value) {
  return value
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');
}

String _escapeHtmlAttribute(String value) {
  return _escapeHtmlText(value)
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&#39;');
}
