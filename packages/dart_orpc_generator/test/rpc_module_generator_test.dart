import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:build/build.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:test/test.dart';

import 'support/generator_test_harness.dart';

void main() {
  group('Given RpcModuleGenerator', () {
    test('Given a module imported along two paths When the builder runs Then the app shares one instance and one client', () async {
      final run = await runModuleBuilder(_diamondImportModuleSource);

      expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
      final container = RegExp(
        r'_\$createAppModuleContainer\(\{.*?\n\}\);',
        dotAll: true,
      ).firstMatch(run.generatedOutput)!.group(0)!;
      expect(RegExp(r'SharedService\(').allMatches(container), hasLength(1));
      expect(RegExp(r'SharedController\(').allMatches(container), hasLength(1));
      expect(
        RegExp(r'FeatureService\(sharedService\)').hasMatch(container),
        isTrue,
      );
      expect(
        RegExp(r'late final shared = ').allMatches(run.generatedOutput),
        hasLength(3),
        reason: 'one getter each in the Shared, Feature and App root clients',
      );
      expect(
        run.generatedOutput,
        contains('late final shared = _sharedModuleClient.shared;'),
      );
      final appSchemas = RegExp(
        r'DtoSchemaRegistry _\$createAppModuleDtoSchemaRegistry\(\) \{[^}]*\}',
      ).firstMatch(run.generatedOutput)!.group(0)!;
      expect(
        RegExp(r'dartOrpcCreateSharedModuleLocalDtoSchemaRegistry\(\)')
            .allMatches(appSchemas),
        hasLength(1),
      );
      expect(
        appSchemas,
        isNot(contains('dartOrpcCreateFeatureModuleDtoSchemaRegistry()')),
      );
    });

    test('Given a module with only providers When the builder runs Then its client stores no unused transports', () async {
      final run = await runModuleBuilder('''
import 'package:dart_orpc/dart_orpc.dart';

final class SharedService {
  const SharedService();
}

@Module(providers: [SharedService], exports: [SharedService])
final class SharedModule {
  const SharedModule();
}
''');

      expect(run.succeeded, isTrue);
      expect(
        run.generatedOutput,
        contains('SharedClient({required RpcClientTransports transports});'),
      );
      expect(run.generatedOutput, isNot(contains('_transports')));
    });

    test(
      'declared REST response metadata is generated and invalid statuses fail',
      () async {
        final source = _validRpcModuleSource.replaceFirst(
          "@RpcMethod(name: 'status')",
          "@RpcMethod(name: 'status', path: RestMapping.get('/status', statusCode: 201, headers: {'x-version': '1'}))",
        );
        expect(source, isNot(_validRpcModuleSource));
        final run = await runModuleBuilder(source);
        expect(run.succeeded, isTrue);
        expect(run.generatedOutput, contains('statusCode: 201'));
        expect(run.generatedOutput, contains("headers: {'x-version': '1'}"));
        final invalid = await runModuleBuilder(
          source.replaceFirst('statusCode: 201', 'statusCode: 99'),
        );
        expect(invalid.succeeded, isFalse);
        expect(
          invalid.errors.join(),
          contains('REST response status must be between 200 and 599'),
        );
      },
    );

    for (final reserved in ['/rpc', '/rpc/', '/rpc/users', 'rpc/:id']) {
      test('Given a REST mapping at "$reserved" When the builder runs Then '
          'it fails because the path serves RPC calls', () async {
        final run = await runModuleBuilder(
          _validRpcModuleSource.replaceFirst(
            "@RpcMethod(name: 'status')",
            "@RpcMethod(name: 'status', path: RestMapping.get('$reserved'))",
          ),
        );

        expect(run.succeeded, isFalse);
        expect(run.errors.join(), contains('is reserved'));
      });
    }

    test('Given a REST mapping that only starts with "/rpc" When the builder '
        'runs Then it succeeds', () async {
      final run = await runModuleBuilder(
        _validRpcModuleSource.replaceFirst(
          "@RpcMethod(name: 'status')",
          "@RpcMethod(name: 'status', path: RestMapping.get('/rpcs'))",
        ),
      );

      expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
    });

    for (final (template, segment, rule) in [
      ('/a/:id?', ':id?', RestRouteTemplateRule.optionalParameter),
      ('/a/:', ':', RestRouteTemplateRule.parameterName),
      ('/a/:9a', ':9a', RestRouteTemplateRule.parameterName),
      ('/a/:valid-name', ':valid-name', RestRouteTemplateRule.parameterName),
      ('/a/{id}', '{id}', RestRouteTemplateRule.braceParameter),
      ('/a/*', '*', RestRouteTemplateRule.wildcard),
      ('/a/:*', ':*', RestRouteTemplateRule.wildcard),
      ('/a/prefix-:id', 'prefix-:id', RestRouteTemplateRule.partialParameter),
      ('/a/items:batch', 'items:batch', RestRouteTemplateRule.partialParameter),
      ('/a/:id/b/:id', ':id', RestRouteTemplateRule.duplicateParameter),
      ('/a/caf%C3%A9', 'caf%C3%A9', RestRouteTemplateRule.percentEncoded),
      ('/a/%20', '%20', RestRouteTemplateRule.percentEncoded),
      ('/a/b?c', 'b?c', RestRouteTemplateRule.invalidCharacter),
      ('/a/b#c', 'b#c', RestRouteTemplateRule.invalidCharacter),
      ('/a/b c', 'b c', RestRouteTemplateRule.invalidCharacter),
    ]) {
      test(
        'Given a REST mapping at "$template" When the builder runs Then '
        'it fails with the template, segment and ${rule.name} hint',
        () async {
          final run = await runModuleBuilder(
            _validRpcModuleSource.replaceFirst(
              "@RpcMethod(name: 'status')",
              "@RpcMethod(name: 'status', path: RestMapping.get(r'$template'))",
            ),
          );

          expect(run.succeeded, isFalse);
          final errors = run.errors.join('\n');
          expect(
            errors,
            contains('RPC method "status" declares an invalid REST'),
          );
          expect(errors, contains('"$template"'));
          expect(errors, contains('segment "$segment"'));
          expect(errors, contains(rule.hint));
          expect(
            run.outputs,
            isNot(contains(AssetId('a', 'lib/example.orpc.dart'))),
          );
        },
      );
    }

    test('Given an SSE mapping at "/events/:id?" When the builder runs Then '
        'it fails with the optional-parameter hint', () async {
      final run = await runModuleBuilder(
        _validStreamingModuleSource.replaceFirst(
          "RestMapping.sse('/channels/:channelId/messages')",
          "RestMapping.sse('/events/:id?')",
        ),
      );

      expect(run.succeeded, isFalse);
      final errors = run.errors.join('\n');
      expect(errors, contains('"/events/:id?"'));
      expect(errors, contains('segment ":id?"'));
      expect(errors, contains(RestRouteTemplateRule.optionalParameter.hint));
    });

    for (final (raw, normalized, parameter) in [
      ('users/:id', '/users/:id', '@PathParam() String id'),
      ('', '/', ''),
    ]) {
      test(
        'Given a REST mapping at "$raw" When the builder runs Then the '
        'path is normalized to "$normalized" and the build succeeds',
        () async {
          final run = await runModuleBuilder(
            _unknownPathBindingSource
                .replaceFirst(
                  "RestMapping.get('/users/:id')",
                  "RestMapping.get('$raw')",
                )
                .replaceFirst("@PathParam('slug') String id", parameter),
          );

          expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
          expect(run.compactOutput, contains("path: '$normalized'"));
        },
      );
    }

    test('Given a route parameter that is not bound When the builder runs '
        'Then the binding check names the core parser parameter', () async {
      final run = await runModuleBuilder(
        _missingPathBindingSource.replaceAll('/users/:id', '/users/:userId'),
      );

      expect(run.succeeded, isFalse);
      expect(
        run.errors.join('\n'),
        contains('route "/users/:userId": userId.'),
      );
    });

    test('When the builder runs for a valid module then it emits registry, metadata, app, and client code', () async {
      final run = await runModuleBuilder(_validRpcModuleSource);

      expect(run.succeeded, isTrue);
      expect(run.outputs, contains(AssetId('a', 'lib/example.orpc.dart')));

      final generatedOutput = run.generatedOutput;
      expect(
        generatedOutput,
        contains(
          'Future<RpcProcedureRegistry> _\$createAppModuleProcedureRegistry({',
        ),
      );
      expect(generatedOutput, contains('class _\$AppModuleContainer {'));
      expect(
        generatedOutput,
        contains('Future<_\$AppModuleContainer> _\$createAppModuleContainer({'),
      );
      expect(
        generatedOutput,
        contains(
          'RpcProcedureRegistry _\$createAppModuleProcedureRegistryFromContainer(',
        ),
      );
      expect(
        generatedOutput,
        contains(
          'ProcedureMetadataRegistry _\$createAppModuleProcedureMetadataRegistry() =>',
        ),
      );
      expect(
        generatedOutput,
        contains('DtoSchemaRegistry _\$createAppModuleDtoSchemaRegistry() {'),
      );
      expect(
        generatedOutput,
        contains(
          'JsonObject _\$createAppModuleOpenApiDocument({OpenApiDocumentOptions? options}) {',
        ),
      );
      expect(
        generatedOutput,
        contains(
          'Future<RestRouteRegistry> _\$createAppModuleRestRouteRegistry({',
        ),
      );
      expect(
        generatedOutput,
        contains(
          'RestRouteRegistry _\$createAppModuleRestRouteRegistryFromContainer(',
        ),
      );
      expect(generatedOutput, contains("method: 'user.getById',"));
      expect(generatedOutput, contains("rpcMethod: 'user.getById',"));
      expect(
        generatedOutput,
        contains('source: ProcedureParameterSourceKind.rpcInput,'),
      );
      expect(generatedOutput, contains("outputTypeCode: 'UserResponseDto',"));
      expect(generatedOutput, contains("methodName: 'status',"));
      expect(
        generatedOutput,
        contains('RpcUnaryProcedure<Null, UserStatusDto>('),
      );
      expect(
        generatedOutput,
        contains('Future<RpcHttpApp> dartOrpcBuildAppModuleRpcApp({'),
      );
      expect(
        generatedOutput,
        contains('extension DartOrpcAppModuleGenerated on AppModule {'),
      );
      expect(generatedOutput, contains('Future<RpcHttpApp> buildRpcApp({'));
      // The app binds what it serves, for tool hosts reading
      // context.appMetadata.
      expect(
        generatedOutput,
        matches(
          RegExp(
            r'appMetadata:\s*RpcAppMetadata\(\s*procedures:\s*'
            r'_\$createAppModuleProcedureMetadataRegistry\(\),\s*'
            r'dtoSchemas:\s*_\$createAppModuleDtoSchemaRegistry\(\),?\s*\)',
          ),
        ),
      );
      for (final option in [
        'bool sseFlushEachChunk = true',
        'bool encodeJsonToBytes = true',
        'int? maxConcurrentRequests',
        'Duration? requestBodyIdleTimeout',
        'RpcHttpServerOptions serverOptions = const RpcHttpServerOptions()',
      ]) {
        // Private builder, public function, and module extension expose options.
        expect(option.allMatches(generatedOutput), hasLength(3));
      }
      for (final option in [
        'sseFlushEachChunk',
        'encodeJsonToBytes',
        'maxConcurrentRequests',
        'requestBodyIdleTimeout',
        'serverOptions',
      ]) {
        expect('$option: $option'.allMatches(generatedOutput), hasLength(3));
      }
      expect(generatedOutput, contains('dartOrpcBuildAppModuleRpcApp('));
      expect(
        generatedOutput,
        contains(
          'JsonObject openApiDocument({OpenApiDocumentOptions? options}) =>',
        ),
      );
      expect(
        generatedOutput,
        contains('dartOrpcCreateAppModuleOpenApiDocument(options: options);'),
      );
      expect(
        generatedOutput,
        contains('final container = await _\$createAppModuleContainer('),
      );
      expect(generatedOutput, contains('procedures: procedures'));
      expect(generatedOutput, contains('restRoutes: restRoutes'));
      expect(generatedOutput, contains('onClose: container.dispose'));
      expect(
        generatedOutput,
        contains(
          '_\$createAppModuleProcedureRegistryFromContainer(container);',
        ),
      );
      expect(
        generatedOutput,
        contains(
          '_\$createAppModuleRestRouteRegistryFromContainer(container);',
        ),
      );
      expect(
        generatedOutput,
        contains('openApiDocument: _\$createAppModuleOpenApiDocument('),
      );
      expect(generatedOutput, contains('docsHtml:'));
      expect(generatedOutput, contains('effectiveDocs.html ??'));
      expect(
        generatedOutput,
        contains('title: effectiveDocs.title ?? effectiveOpenApiTitle,'),
      );
      expect(generatedOutput, contains('openApiPath: effectiveOpenApiPath,'));
      expect(generatedOutput, contains('docsPath: effectiveDocs.docsPath,'));
      expect(
        generatedOutput,
        contains('docsBasicAuth: effectiveDocs.basicAuth,'),
      );
      expect(generatedOutput, contains('middleware: middleware,'));
      expect(generatedOutput, contains('routes: routes,'));
      expect(
        generatedOutput,
        contains('Iterable<RpcHttpRoute> routes = const []'),
      );
      expect(
        countMatches(
          run.compactOutput,
          builtProvider('userService', 'UserService()'),
        ),
        1,
      );
      expect(
        countMatches(
          run.compactOutput,
          builtController('userController', 'UserController(userService)'),
        ),
        1,
      );
      expect(generatedOutput, contains('class AppClient {'));
      expect(
        generatedOutput,
        contains('late final user = UserClient(_transports);'),
      );
      expect(generatedOutput, contains('Future<UserStatusDto> status() {'));
    });

    test('When client DTOs live in a separate contract library then the generated module library re-exports that contract library', () async {
      final run = await runModuleBuilder(
        _splitContractModuleSource,
        additionalSources: {'lib/contracts.dart': _splitContractDtoSource},
      );

      expect(run.succeeded, isTrue);
      expect(
        run.generatedOutput,
        contains("export 'package:a/contracts.dart';"),
      );
    });

    test('When a DTO output implements RpcJsonBytes then RPC and REST both pass it through, decided at generation time', () async {
      final run = await runModuleBuilder(_jsonBytesOutputModuleSource);

      expect(run.succeeded, isTrue);
      final output = run.generatedOutput;
      expect(
        output,
        contains(
          'RpcUnaryProcedure<Null, FastDto>(\n'
          "      method: 'items.fast',\n"
          '      decodeInput: (rawInput) =>\n'
          "          expectNoRpcInput(rawInput, context: 'RPC method \"items.fast\"'),\n"
          '      encodeOutput: (output) => output,',
        ),
      );
      expect(
        output,
        contains(
          'RpcUnaryProcedure<Null, PlainDto>(\n'
          "      method: 'items.plain',\n"
          '      decodeInput: (rawInput) =>\n'
          "          expectNoRpcInput(rawInput, context: 'RPC method \"items.plain\"'),\n"
          '      encodeOutput: (output) => output.toJson(),',
        ),
      );
      expect(
        output,
        contains(
          'final output = container.itemsController.fast();\n'
          '        return output;',
        ),
      );
      expect(
        output,
        contains(
          'final output = await container.itemsController.plain();\n'
          '        return output.toJson();',
        ),
      );
      expect(output, isNot(contains('is RpcJsonBytes')));
    });

    test('When a module is generated then registries are built once, without unused wrappers', () async {
      final run = await runModuleBuilder(_jsonBytesOutputModuleSource);

      expect(run.succeeded, isTrue);
      final output = run.generatedOutput;
      expect(output, isNot(contains('unused_element')));
      expect(output, isNot(contains('LocalProcedureRegistry')));
      expect(output, isNot(contains('LocalRestRouteRegistry')));
      expect(output, isNot(contains('LocalProcedureMetadataRegistry')));
      expect(
        countMatches(
          output,
          'final ProcedureMetadataRegistry _\$appModuleProcedureMetadata =',
        ),
        1,
      );
      expect(countMatches(output, 'ProcedureMetadataRegistry(['), 1);
      expect(output, isNot(contains('...localProcedures')));
      expect(output, isNot(contains('...localRestRoutes')));
    });

    test('When a module is generated then every buildRpcApp entry point declares the same parameters', () async {
      final run = await runModuleBuilder(_jsonBytesOutputModuleSource);

      expect(run.succeeded, isTrue);
      final output = run.generatedOutput;
      final private = _parameterList(
        output,
        r'Future<RpcHttpApp> _$buildAppModuleRpcApp({',
      );
      final public = _parameterList(
        output,
        'Future<RpcHttpApp> dartOrpcBuildAppModuleRpcApp({',
      );
      final extension = _parameterList(
        output,
        'Future<RpcHttpApp> buildRpcApp({',
      );

      expect(private, anyElement(startsWith('RpcContextBindings bindings')));
      expect(
        private,
        anyElement(startsWith('RpcHttpServerOptions serverOptions')),
      );
      expect(public, private);
      expect(extension, private);
    });

    test('When unary methods return scalars or void then generated codecs preserve their public contracts', () async {
      final run = await runModuleBuilder(_scalarAndVoidOutputModuleSource);

      expect(run.succeeded, isTrue);
      final output = run.generatedOutput;
      expect(output, contains('RpcUnaryProcedure<Null, String>('));
      expect(output, contains('encodeOutput: (output) => output,'));
      expect(output, contains('Future<String> greeting() {'));
      expect(output, contains('decode: (json) => json as String'));
      expect(output, contains('RpcUnaryProcedure<Null, Null>('));
      expect(output, contains("outputTypeCode: 'void',"));
      expect(output, contains('Future<void> clear() async {'));
      expect(output, contains('Future<void> clearLater() async {'));
      expect(output, contains('decode: (_) => null'));
      expect(output, contains('container.statusController.clear();'));
      expect(
        output,
        contains('await container.statusController.clearLater();'),
      );
    });

    test('When controller and method guards are declared then the generated module resolves guard providers and runs them for both RPC and REST', () async {
      final run = await runModuleBuilder(_guardedRpcModuleSource);

      expect(run.succeeded, isTrue);

      final generatedOutput = run.generatedOutput;
      expect(
        run.compactOutput,
        contains(builtProvider('authGuard', 'AuthGuard()')),
      );
      expect(
        run.compactOutput,
        contains(builtProvider('userReadGuard', 'UserReadGuard(userService)')),
      );
      expect(
        generatedOutput,
        contains("metadata: metadataRegistry['user.getById']!,"),
      );
      expect(
        countMatches(
          generatedOutput,
          'guards: [container.authGuard, container.userReadGuard],',
        ),
        2,
      );
      expect(
        generatedOutput,
        contains("guardTypes: ['AuthGuard', 'UserReadGuard'],"),
      );
      expect(
        generatedOutput,
        contains(
          "securityRequirements: [ProcedureSecurityRequirement('bearerAuth')],",
        ),
      );
      expect(generatedOutput, contains('customMetadata: ['));
      expect(generatedOutput, contains("'allOf': ['tenant.active'],"));
      expect(
        generatedOutput,
        contains("'anyOf': ['user.read', 'user.admin'],"),
      );
    });

    test('When a module includes a REST-enabled method then it emits procedure metadata for explicit REST parameters', () async {
      final run = await runModuleBuilder(_validRestMetadataSource);

      expect(run.succeeded, isTrue);

      final generatedOutput = run.generatedOutput;
      expect(
        generatedOutput,
        contains(
          'ProcedureMetadataRegistry _\$createAppModuleProcedureMetadataRegistry() =>',
        ),
      );
      expect(
        generatedOutput,
        contains('DtoSchemaRegistry _\$createAppModuleDtoSchemaRegistry() {'),
      );
      expect(
        generatedOutput,
        contains(
          'JsonObject _\$createAppModuleOpenApiDocument({OpenApiDocumentOptions? options}) {',
        ),
      );
      expect(
        generatedOutput,
        contains(
          'Future<RestRouteRegistry> _\$createAppModuleRestRouteRegistry({',
        ),
      );
      expect(generatedOutput, contains("rpcMethod: 'user.getById',"));
      expect(generatedOutput, contains("rpcMethod: 'user.findBySlug',"));
      expect(
        generatedOutput,
        contains(
          "path: RestProcedureMetadata(method: 'GET', path: '/users/:id'),",
        ),
      );
      expect(
        generatedOutput,
        contains("description: 'Find a user by route-bound id.',"),
      );
      expect(generatedOutput, contains("tags: ['user', 'lookup'],"));
      expect(
        generatedOutput,
        contains('DtoSchemaRegistry _\$createAppModuleDtoSchemaRegistry() {'),
      );
      expect(generatedOutput, contains("parameterName: 'id',"));
      expect(generatedOutput, contains("wireName: 'id',"));
      expect(
        generatedOutput,
        contains('source: ProcedureParameterSourceKind.path,'),
      );
      expect(generatedOutput, contains("parameterName: 'view',"));
      expect(generatedOutput, contains("wireName: 'include',"));
      expect(
        generatedOutput,
        contains('source: ProcedureParameterSourceKind.query,'),
      );
      expect(generatedOutput, contains("method: 'GET',"));
      expect(generatedOutput, contains("path: '/users/:id',"));
      expect(generatedOutput, contains('final id = decodeRestValue('));
      expect(generatedOutput, contains("rawValue: pathParameters['id'],"));
      expect(generatedOutput, contains('final view = decodeRestValue('));
      expect(
        generatedOutput,
        matches(RegExp(r"lookupRestQueryParameter\(\s*request,\s*'include',")),
      );
      expect(
        generatedOutput,
        contains('RpcUnaryProcedure<GetUserDto, UserResponseDto>('),
      );
    });

    for (final (label, annotation) in [
      ('path parameter', "@FromPath('userId')"),
      ('query parameter', "@FromQuery('view')"),
      ('header', "@FromHeader('x-tenant-id')"),
    ]) {
      test(
        'When a $label DTO field has a renamed JSON key then generation fails',
        () async {
          final run = await runModuleBuilder(
            _withRenamedJsonKey(_sharedRpcAndRestGetSource, annotation),
          );

          expect(run.succeeded, isFalse);
          expect(
            run.errors.join('\n'),
            contains('from a $label, but its JSON key is "renamed_key"'),
          );
        },
      );
    }

    test('When a REST-enabled method uses DTO field source annotations then it emits shared path, query, and header bindings from the same procedure', () async {
      final run = await runModuleBuilder(_sharedRpcAndRestGetSource);

      expect(run.succeeded, isTrue);

      final generatedOutput = run.generatedOutput;
      expect(generatedOutput, contains("method: 'user.getById',"));
      expect(
        generatedOutput,
        contains(
          "path: RestProcedureMetadata(method: 'GET', path: '/users/:userId'),",
        ),
      );
      expect(
        generatedOutput,
        contains("description: 'Resolve a user by id from a shared contract.'"),
      );
      expect(generatedOutput, contains("rawInput['id'] = decodeRestValue("));
      expect(generatedOutput, contains("rawValue: pathParameters['userId'],"));
      // Aliased bindings report validation issues at the DTO JSON key.
      for (final key in ['id', 'include', 'tenantId']) {
        expect(generatedOutput, contains("inputKey: '$key',"));
      }
      expect(
        generatedOutput,
        contains("rawInput['include'] = decodeOptionalRestValue("),
      );
      expect(
        generatedOutput,
        matches(
          RegExp(
            r"lookupRestQueryParameter\(\s*request,\s*'view',\s*inputKey: '",
          ),
        ),
      );
      expect(
        generatedOutput,
        contains("rawInput['tenantId'] = decodeOptionalRestValue("),
      );
      expect(
        generatedOutput,
        contains("lookupRestHeader(request.headers, 'x-tenant-id')"),
      );
      expect(
        generatedOutput,
        contains('final input = ((rawInput) => GetUserDto.fromJson('),
      );
      expect(
        generatedOutput,
        contains('context: \'RPC method "user.getById" input\','),
      );
      expect(
        generatedOutput,
        contains('container.userController.getById(context, input)'),
      );
      expect(generatedOutput, contains("parameterName: 'include',"));
      expect(
        generatedOutput,
        contains('source: ProcedureParameterSourceKind.query,'),
      );
      expect(generatedOutput, contains("wireName: 'view',"));
      expect(generatedOutput, contains("parameterName: 'tenantId',"));
      expect(
        generatedOutput,
        contains('source: ProcedureParameterSourceKind.header,'),
      );
      expect(generatedOutput, contains("wireName: 'x-tenant-id',"));
    });

    test('When a required DTO header is generated then the client requires typed request options', () async {
      final source = _sharedRpcAndRestBodySource
          .replaceFirst(
            'const UpdateUserDto({required this.id, required this.name, this.tenantId});',
            'const UpdateUserDto({required this.id, required this.name, required this.tenantId});',
          )
          .replaceFirst(
            "tenantId: object['tenantId'] as String?,",
            "tenantId: object['tenantId'] as String,",
          )
          .replaceFirst('final String? tenantId;', 'final String tenantId;');
      final run = await runModuleBuilder(source);

      expect(run.succeeded, isTrue);
      expect(
        run.generatedOutput,
        contains('final class UserUpdateRequestOptions'),
      );
      expect(
        run.generatedOutput,
        contains('required UserUpdateRequestOptions requestOptions'),
      );
      expect(
        run.generatedOutput,
        contains("..removeWhere((key, _) => ['tenantId'].contains(key))"),
      );
      expect(
        run.compactOutput,
        contains(
          "options: requestOptions.call, headerFields: [RpcHeaderField("
          "'x-tenant-id', text: requestOptions.tenantId, field: 'tenantId', "
          'json: requestOptions.tenantId)]',
        ),
      );
    });

    for (final (type, text, json) in [
      ('int', 'requestOptions.tenantId.toString()', 'requestOptions.tenantId'),
      (
        'double',
        'requestOptions.tenantId.toString()',
        'requestOptions.tenantId',
      ),
      ('bool', 'requestOptions.tenantId.toString()', 'requestOptions.tenantId'),
      (
        'DateTime',
        'requestOptions.tenantId.toUtc().toIso8601String()',
        'requestOptions.tenantId.toUtc().toIso8601String()',
      ),
      (
        'Tier',
        r"switch (requestOptions.tenantId) { Tier.free => 'free', Tier.paid => '\$paid'}",
        r"switch (requestOptions.tenantId) { Tier.free => 'free', Tier.paid => '\$paid'}",
      ),
    ]) {
      test(
        'When a required DTO header is a $type then the client sends its text',
        () async {
          final source = _sharedRpcAndRestBodySource
              .replaceFirst(
                'const UpdateUserDto({required this.id, required this.name, this.tenantId});',
                'const UpdateUserDto({required this.id, required this.name, required this.tenantId});',
              )
              .replaceFirst(
                "tenantId: object['tenantId'] as String?,",
                "tenantId: object['tenantId'] as $type,",
              )
              .replaceFirst('final String? tenantId;', 'final $type tenantId;');
          final run = await runModuleBuilder(
            "$source\nenum Tier { free, @JsonValue(r'\$paid') paid }"
                .replaceFirst(
                  "part 'example.g.dart';",
                  "import 'package:json_annotation/json_annotation.dart';\npart 'example.g.dart';",
                ),
          );

          expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
          expect(
            run.compactOutput,
            contains(
              "RpcHeaderField('x-tenant-id', text: $text, field: 'tenantId', "
              'json: $json)',
            ),
          );
        },
      );
    }

    test('When names and paths hold a quote or a dollar sign then they are escaped in the output', () async {
      final run = await runModuleBuilder(
        _sharedRpcAndRestBodySource
            .replaceFirst("name: 'update'", r"name: r'up$date'")
            .replaceFirst("'/users/:userId'", r'''r"/it's/$users/:userId"''')
            .replaceFirst("'x-tenant-id'", r"r'x-$tenant'"),
      );

      expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
      final parsed = parseString(content: run.generatedOutput);
      expect(parsed.errors, isEmpty);
      final interpolated = <String>[];
      parsed.unit.accept(_InterpolationFinder(interpolated));
      expect(interpolated, isEmpty);
      final output = run.compactOutput;
      expect(output, contains(r"method: 'user.up\$date'"));
      expect(output, contains(r"path: '/it\'s/\$users/:userId'"));
      expect(output, contains(r"route: 'POST /it\'s/\$users/:userId'"));
      expect(output, contains(r"wireName: 'x-\$tenant'"));
    });

    test('When a REST-enabled method uses @RpcInput(binding: ...) field refs for a POST route then it emits path, header, and body merging code', () async {
      final run = await runModuleBuilder(_sharedRpcAndRestBodySource);

      expect(run.succeeded, isTrue);

      final generatedOutput = run.generatedOutput;
      expect(
        generatedOutput,
        contains(
          "path: RestProcedureMetadata(method: 'POST', path: '/users/:userId'),",
        ),
      );
      expect(
        generatedOutput,
        contains('final rawInput = decodeRestRpcInputBody('),
      );
      expect(generatedOutput, isNot(contains('request.body.trim()')));
      expect(generatedOutput, contains("rawInput['id'] = decodeRestValue("));
      expect(generatedOutput, contains("rawValue: pathParameters['userId'],"));
      expect(
        generatedOutput,
        contains("rawInput['tenantId'] = decodeOptionalRestValue("),
      );
      expect(
        generatedOutput,
        contains("lookupRestHeader(request.headers, 'x-tenant-id')"),
      );
      expect(generatedOutput, contains("parameterName: 'input',"));
      expect(
        generatedOutput,
        contains('source: ProcedureParameterSourceKind.body,'),
      );
    });

    test('When a module imports another module and consumes its exported provider then the builder emits a flattened app graph', () async {
      final run = await runModuleBuilder(_nestedModuleSource);

      expect(run.succeeded, isTrue);

      final generatedOutput = run.generatedOutput;
      expect(
        run.compactOutput,
        contains(
          builtController('userController', 'UserController(userService)'),
        ),
      );
      expect(
        run.compactOutput,
        contains(
          builtController('adminController', 'AdminController(userService)'),
        ),
      );
      expect(
        run.compactOutput,
        contains(
          builtController('userController', 'UserController(userService)'),
        ),
      );
      expect(generatedOutput, isNot(contains('userModuleRuntime')));
      expect(
        generatedOutput,
        contains('container.userController.getById(context, input)'),
      );
      expect(
        generatedOutput,
        contains('container.adminController.lookup(context, input)'),
      );
      expect(generatedOutput, contains("method: 'user.getById',"));
      expect(generatedOutput, contains("method: 'admin.lookup',"));
      expect(
        generatedOutput,
        contains('late final user = UserClient(_transports);'),
      );
      expect(
        generatedOutput,
        contains('late final admin = AdminClient(_transports);'),
      );
    });

    test('When a binding factory is a constructor tear-off then the generated container calls that constructor', () async {
      final run = await runModuleBuilder(_constructorFactoryBindingsSource);

      expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
      expect(
        run.compactOutput,
        contains(builtProvider('clock', 'Clock.system()')),
      );
      expect(
        run.compactOutput,
        contains(builtProvider('ledger', 'Ledger(clock)')),
      );
    });

    test('When provider bindings map interfaces and factories then constructor dependencies are injected and optional ones stay optional', () async {
      final run = await runModuleBuilder(_providerBindingsSource);

      expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
      expect(
        run.compactOutput,
        contains(builtProvider('userRepository', 'MemoryUserRepository()')),
      );
      expect(
        run.compactOutput,
        contains(
          builtProvider('genericRepository', 'MemoryGenericRepository()'),
        ),
      );
      expect(
        run.compactOutput,
        contains(
          builtProvider('searchClient', 'createSearchClient(userRepository)'),
        ),
      );
      expect(
        run.compactOutput,
        contains(builtProvider('optionalService', 'OptionalService()')),
      );
      expect(
        run.compactOutput,
        contains(
          builtProvider(
            'repositoryService',
            'RepositoryService(userRepository, searchClient: searchClient)',
          ),
        ),
      );
      expect(
        run.generatedOutput,
        contains('Future<void> dispose() => _scope.dispose();'),
        reason: 'the scope disposes what it owns, in reverse build order',
      );
      final buildOrder = [
        'optionalService',
        'userRepository',
        'genericRepository',
        'searchClient',
        'repositoryService',
      ].map((name) => run.compactOutput.indexOf('final $name = ')).toList();
      expect(buildOrder, everyElement(isNot(-1)));
      expect(buildOrder, orderedEquals([...buildOrder]..sort()));
      expect(run.generatedOutput, contains('onClose: container.dispose,'));
      expect(run.generatedOutput, isNot(contains('required Logger logger')));
      expect(parseString(content: run.generatedOutput).errors, isEmpty);
    });

    test(
      'When a class binding targets an abstract class then generation fails',
      () async {
        final run = await runModuleBuilder(_abstractProviderBindingSource);

        expect(run.succeeded, isFalse);
        expect(run.errors.join('\n'), contains('must be concrete'));
      },
    );

    test(
      'When a provider is private then generation reports inaccessible DI type',
      () async {
        final run = await runModuleBuilder(_privateProviderSource);

        expect(run.succeeded, isFalse);
        expect(run.errors.join('\n'), contains('must be public'));
      },
    );

    test('When a reachable global module exports a provider then feature modules consume one application instance', () async {
      final run = await runModuleBuilder(_globalModuleSource);

      expect(run.succeeded, isTrue);
      expect(
        run.generatedOutput,
        contains(r'Future<_$AppModuleContainer> _$createAppModuleContainer({'),
      );
      expect(
        run.compactOutput,
        contains(builtProvider('database', 'Database()')),
      );
      expect(
        run.compactOutput,
        contains(builtProvider('todoService', 'TodoService(database)')),
      );
      expect(
        run.compactOutput,
        contains(
          builtController('todoController', 'TodoController(todoService)'),
        ),
      );
      expect(run.generatedOutput, contains(r'class _$TodoModuleContainer'));
      expect(run.generatedOutput, contains('required Database database'));
    });

    test('When a global provider is private then an unrelated feature cannot consume it', () async {
      final run = await runModuleBuilder(_privateGlobalProviderSource);

      expect(run.succeeded, isFalse);
      expect(
        run.errors.join('\n'),
        contains('Export the provider from that module.'),
      );
    });

    test('When two global modules export the same provider then generation reports the conflict', () async {
      final run = await runModuleBuilder(_duplicateGlobalProviderSource);

      expect(run.succeeded, isFalse);
      expect(run.errors.join('\n'), contains('Global provider "Database"'));
    });

    test('When a global module privately redeclares an exported global provider then generation reports the conflict', () async {
      final run = await runModuleBuilder(_privateGlobalShadowSource);

      expect(run.succeeded, isFalse);
      expect(run.errors.join('\n'), contains('shadows a global provider'));
    });

    test('When a module re-exports an imported module then downstream modules can resolve its providers', () async {
      final run = await runModuleBuilder(_reExportedModuleSource);

      expect(run.succeeded, isTrue);

      final generatedOutput = run.generatedOutput;
      expect(
        run.compactOutput,
        contains(
          builtController('adminController', 'AdminController(userService)'),
        ),
      );
      expect(generatedOutput, contains("method: 'admin.lookup',"));
    });

    test('When a module imports another module through an intermediate module then composed client getters avoid transitive type references', () async {
      final run = await runModuleBuilder(_transitiveClientCompositionSource);

      expect(run.succeeded, isTrue);

      final generatedOutput = run.generatedOutput;
      expect(
        generatedOutput,
        contains(
          'late final ApiClient _apiModuleClient = ApiClient(transports: _transports);',
        ),
      );
      expect(
        generatedOutput,
        contains('late final user = _apiModuleClient.user;'),
      );
      expect(
        generatedOutput,
        isNot(contains('late final UserClient user = _apiModuleClient.user;')),
      );
    });

    test('When a module imports another module from a separate library then the generated module library re-exports the child generated library', () async {
      final run = await runModuleBuilder(
        _importingModuleSource,
        additionalSources: {'lib/api_module.dart': _importedApiModuleSource},
      );

      expect(run.succeeded, isTrue);
      expect(
        run.generatedOutput,
        contains("export 'package:a/api_module.orpc.dart';"),
      );
    });

    test('When a feature has an external provider dependency then the builder emits a typed requirement', () async {
      final run = await runModuleBuilder(_missingProviderDependencySource);

      expect(run.succeeded, isTrue);
      expect(
        run.generatedOutput,
        contains('required MissingDependency missingDependency'),
      );
      expect(run.generatedOutput, contains('UserService(missingDependency)'));
      expect(
        run.generatedOutput,
        matches(
          RegExp(
            r'Future<RpcProcedureRegistry> procedureRegistry\(\{\s*required MissingDependency missingDependency,'
            r'\s*AppModuleOverrides overrides = const AppModuleOverrides\(\),?\s*\}\)',
          ),
        ),
        reason: 'the extension must accept and forward the requirement',
      );
      expect(
        run.generatedOutput,
        matches(
          RegExp(
            r'Future<RestRouteRegistry> restRouteRegistry\(\{\s*required MissingDependency missingDependency,'
            r'\s*AppModuleOverrides overrides = const AppModuleOverrides\(\),?\s*\}\)',
          ),
        ),
      );
      expect(parseString(content: run.generatedOutput).errors, isEmpty);
    });

    test('When a guard is declared but no module provides it then the builder emits a typed requirement', () async {
      final run = await runModuleBuilder(_missingGuardProviderSource);

      expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
      expect(run.generatedOutput, contains('required AuthGuard authGuard'));
      expect(
        run.generatedOutput,
        matches(
          RegExp(
            r'Future<RpcProcedureRegistry> procedureRegistry\(\{\s*required AuthGuard authGuard,',
          ),
        ),
        reason: 'the guard is passed in like a missing provider dependency',
      );
      expect(
        run.generatedOutput,
        contains('final AuthGuard authGuard;'),
        reason: 'procedures read their guards from the container',
      );
      expect(run.generatedOutput, contains('container.authGuard'));
      expect(parseString(content: run.generatedOutput).errors, isEmpty);
    });

    test('When a feature module uses a guard a global module exports then it generates alone and in the app', () async {
      final run = await runModuleBuilder(_globalGuardSource);

      expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
      expect(
        run.generatedOutput,
        matches(
          RegExp(
            r'Future<RpcProcedureRegistry> procedureRegistry\(\{\s*AppModuleOverrides overrides',
          ),
        ),
        reason: 'the app graph sees the global export, so nothing is passed in',
      );
      expect(
        run.generatedOutput,
        matches(
          RegExp(
            r'dartOrpcCreateUserModuleRuntime\(\{\s*required AuthGuard authGuard,?\s*\}\)',
          ),
        ),
        reason:
            'built alone, the feature module takes the guard like a dependency',
      );
      expect(
        run.generatedOutput,
        matches(
          RegExp(
            r'_\$UserModuleContainer\(\s*this\._scope,\s*\{[^}]*required this\.authGuard',
          ),
        ),
        reason: 'and keeps it for its procedures',
      );
      expect(parseString(content: run.generatedOutput).errors, isEmpty);
    });

    test('When provider constructors form a cycle then generation reports the full cycle', () async {
      final run = await runModuleBuilder(_providerCycleSource);

      expect(run.succeeded, isFalse);
      expect(
        run.errors.join('\n'),
        contains(
          'Provider dependency cycle: FirstService -> SecondService -> FirstService',
        ),
      );
    });

    test('When a module import entry is not annotated with Module then generation fails', () async {
      final run = await runModuleBuilder(_invalidImportedModuleSource);

      expect(run.succeeded, isFalse);
      expect(
        run.errors.join('\n'),
        contains(
          '@Module.imports entries must be classes annotated with @Module.',
        ),
      );
    });

    test('When a module exports a provider that is not local or imported then generation fails', () async {
      final run = await runModuleBuilder(_unknownExportSource);

      expect(run.succeeded, isFalse);
      expect(
        run.errors.join('\n'),
        contains(
          'Module "AppModule" may only export its own providers or providers/modules from @Module.imports. Unknown export "UserService".',
        ),
      );
    });

    test('When module imports are circular then generation fails', () async {
      final run = await runModuleBuilder(_circularModuleImportsSource);

      expect(run.succeeded, isFalse);
      expect(
        run.errors.join('\n'),
        contains(
          'Detected circular @Module.imports chain: AppModule -> UserModule -> AppModule.',
        ),
      );
    });

    test('When a REST-enabled method mixes @RpcInput with explicit REST source parameters then generation fails', () async {
      final run = await runModuleBuilder(_mixedRpcInputAndRestParamsSource);

      expect(run.succeeded, isFalse);
      expect(
        run.errors.join('\n'),
        contains(
          'RPC method "getById" may not mix @RpcInput with @PathParam, @QueryParam, or @Body.',
        ),
      );
    });

    test('When a REST-enabled method declares more than one body parameter then generation fails', () async {
      final run = await runModuleBuilder(_multipleBodyParametersSource);

      expect(run.succeeded, isFalse);
      expect(
        run.errors.join('\n'),
        contains(
          'RPC method "updateUser" may declare at most one @Body parameter.',
        ),
      );
    });

    test('When a REST-enabled method is missing a path placeholder binding then generation fails', () async {
      final run = await runModuleBuilder(_missingPathBindingSource);

      expect(run.succeeded, isFalse);
      expect(
        run.errors.join('\n'),
        contains(
          'RPC method "getById" must declare @PathParam bindings for route "/users/:id": id.',
        ),
      );
    });

    test('When a REST-enabled method binds a path parameter not present in the route then generation fails', () async {
      final run = await runModuleBuilder(_unknownPathBindingSource);

      expect(run.succeeded, isFalse);
      expect(
        run.errors.join('\n'),
        contains(
          'RPC method "getById" declares @PathParam bindings not present in route "/users/:id": slug.',
        ),
      );
    });

    test('When a method uses REST source annotations without a REST mapping then generation fails', () async {
      final run = await runModuleBuilder(_restSourceWithoutRestMappingSource);

      expect(run.succeeded, isFalse);
      expect(
        run.errors.join('\n'),
        contains(
          'RPC method "getById" may only use @PathParam, @QueryParam, or @Body when RpcMethod(path: ...) is declared.',
        ),
      );
    });

    test('When a method declares duplicate query parameter wire names then generation fails', () async {
      final run = await runModuleBuilder(_duplicateQueryWireNamesSource);

      expect(run.succeeded, isFalse);
      expect(
        run.errors.join('\n'),
        contains(
          'RPC method "search" declares duplicate @QueryParam wire name "include".',
        ),
      );
    });

    test('When a method returns a typed stream then the builder emits one streaming contract for RPC, SSE, OpenAPI, and the client', () async {
      final run = await runModuleBuilder(_validStreamingModuleSource);

      expect(run.succeeded, isTrue);

      final generatedOutput = run.generatedOutput;
      expect(
        generatedOutput,
        contains('RpcStreamProcedure<WatchInput, MessageDto>('),
      );
      expect(generatedOutput, contains('kind: RpcProcedureKind.serverStream,'));
      expect(
        generatedOutput,
        contains('RestStreamRoute.withInput<WatchInput>('),
      );
      expect(generatedOutput, contains('responseKind: RestResponseKind.sse,'));
      expect(
        generatedOutput,
        contains("rawValue: pathParameters['channelId'],"),
      );
      expect(
        generatedOutput,
        matches(RegExp(r"lookupRestQueryParameter\(\s*request,\s*'after',")),
      );
      expect(
        generatedOutput,
        contains("lookupRestHeader(request.headers, 'x-tenant-id')"),
      );
      expect(
        generatedOutput,
        contains('Stream<MessageDto> watchMessages(WatchInput input) {'),
      );
      expect(
        generatedOutput,
        contains("_transports.requireStreaming('chat.watchMessages')"),
      );
    });

    test('When a stream uses RestMapping.ssePost then its SSE route is POST '
        'and reads the input from the body', () async {
      final source = _validStreamingModuleSource
          .replaceFirst(
            "RestMapping.sse('/channels/:channelId/messages')",
            "RestMapping.ssePost('/messages')",
          )
          .replaceFirst(
            RegExp(r'@RpcInput\(\s*binding:[\s\S]*?\)\s*WatchInput input'),
            '@RpcInput() WatchInput input',
          );
      expect(source, contains('@RpcInput() WatchInput input'));

      final run = await runModuleBuilder(source);

      expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
      final output = run.compactOutput;
      expect(
        output,
        contains(
          "RestStreamRoute.withInput<WatchInput>(method: 'POST', path: '/messages',",
        ),
      );
      expect(
        output,
        contains("decodeRestRpcInputBody(request, route: 'POST /messages'"),
      );
      expect(
        output,
        contains(
          "RestProcedureMetadata(method: 'POST', path: '/messages', "
          'responseKind: RestResponseKind.sse',
        ),
      );
      expect(output, isNot(contains('lookupRestQueryParameter(')));
    });

    test(
      'When a unary method declares an SSE mapping then generation fails',
      () async {
        final run = await runModuleBuilder(_unarySseModuleSource);

        expect(run.succeeded, isFalse);
        expect(
          run.errors.join('\n'),
          contains(
            'Unary RPC method "watch" may not use RestMapping.sse or RestMapping.ssePost.',
          ),
        );
      },
    );

    test('When a streaming method declares a JSON REST mapping then generation fails', () async {
      final run = await runModuleBuilder(_streamJsonRestModuleSource);

      expect(run.succeeded, isFalse);
      expect(
        run.errors.join('\n'),
        contains(
          'Streaming RPC method "watch" must use RestMapping.sse or RestMapping.ssePost when a REST mapping is declared.',
        ),
      );
    });

    test('When a method future-wraps a stream then generation fails', () async {
      final run = await runModuleBuilder(_futureStreamModuleSource);

      expect(run.succeeded, isFalse);
      expect(
        run.errors.join('\n'),
        contains(
          'RPC method "watch" must return Stream<T> directly, not Future<Stream<T>>.',
        ),
      );
    });

    for (final scenario in <(String, String, String)>[
      (
        'raw Stream',
        'Stream',
        'must return a non-nullable Stream<T> with one event type',
      ),
      (
        'nullable Stream',
        'Stream<MessageDto>?',
        'must return a non-nullable Stream<T> with one event type',
      ),
      (
        'nested Stream',
        'Stream<Stream<MessageDto>>',
        'may not return a nested Stream<Stream<T>>',
      ),
    ]) {
      test(
        'When a method returns ${scenario.$1} then generation fails',
        () async {
          final run = await runModuleBuilder(
            _streamShapeModuleSource.replaceFirst('RETURN_TYPE', scenario.$2),
          );

          expect(run.succeeded, isFalse);
          expect(run.errors.join('\n'), contains(scenario.$3));
        },
      );
    }

    test('When a stream returns scalar events then generation uses identity codecs', () async {
      final run = await runModuleBuilder(
        _streamShapeModuleSource.replaceFirst('RETURN_TYPE', 'Stream<String>'),
      );

      expect(run.succeeded, isTrue);
      expect(
        run.generatedOutput,
        contains('RpcStreamProcedure<Null, String>('),
      );
      expect(run.generatedOutput, contains('decode: (json) => json as String'));
    });

    test(
      'When a typed stream omits REST mapping then it remains WebSocket-only',
      () async {
        final run = await runModuleBuilder(
          _streamShapeModuleSource.replaceFirst(
            'RETURN_TYPE',
            'Stream<MessageDto>',
          ),
        );

        expect(run.succeeded, isTrue);
        expect(
          run.generatedOutput,
          contains('RpcStreamProcedure<Null, MessageDto>('),
        );
        expect(run.generatedOutput, contains('Stream<MessageDto> watch() {'));
        expect(run.generatedOutput, isNot(contains('RestStreamRoute')));
      },
    );

    test('Given a stream DTO inherits its codec when generation runs then it is supported', () async {
      final run = await runModuleBuilder(_inheritedStreamCodecModuleSource);

      expect(run.succeeded, isTrue);
      expect(
        run.generatedOutput,
        contains('RpcStreamProcedure<Null, MessageDto>('),
      );
    });

    test(
      'When an SSE stream binds a request body then generation fails',
      () async {
        final run = await runModuleBuilder(_sseBodyBindingModuleSource);

        expect(run.succeeded, isFalse);
        expect(
          run.errors.join('\n'),
          contains('may not bind @RpcInput(binding: ...) body fields'),
        );
      },
    );
  });
}

const _validStreamingModuleSource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';

part 'example.g.dart';

@Module(controllers: [ChatController])
final class AppModule {
  const AppModule();
}

@Controller('chat')
final class ChatController {
  @RpcMethod(
    name: 'watchMessages',
    path: RestMapping.sse('/channels/:channelId/messages'),
  )
  Stream<MessageDto> watchMessages(
    RpcContext context,
    @RpcInput(
      binding: RpcInputBinding(
        path: [RpcInputField(WatchInputFields.channelId)],
        query: [RpcInputField(WatchInputFields.after)],
        headers: [
          RpcInputField(WatchInputFields.tenantId, 'x-tenant-id'),
        ],
      ),
    )
    WatchInput input,
  ) async* {
    yield MessageDto(id: input.channelId, text: input.after ?? 'first');
  }
}

final class WatchInputFields {
  const WatchInputFields._();

  static const channelId = 'channelId';
  static const after = 'after';
  static const tenantId = 'tenantId';
}

final class WatchInput {
  const WatchInput({
    required this.channelId,
    required this.after,
    required this.tenantId,
  });

  factory WatchInput.fromJson(Object? json) {
    final object = expectJsonObject(json, context: 'WatchInput');
    return WatchInput(
      channelId: expectStringField(object, 'channelId'),
      after: optionalStringField(object, 'after'),
      tenantId: optionalStringField(object, 'tenantId'),
    );
  }

  final String channelId;
  final String? after;
  final String? tenantId;

  JsonObject toJson() => {
    'channelId': channelId,
    'after': after,
    'tenantId': tenantId,
  };
}

final class MessageDto {
  const MessageDto({required this.id, required this.text});

  factory MessageDto.fromJson(Object? json) {
    final object = expectJsonObject(json, context: 'MessageDto');
    return MessageDto(
      id: expectStringField(object, 'id'),
      text: expectStringField(object, 'text'),
    );
  }

  final String id;
  final String text;

  JsonObject toJson() => {'id': id, 'text': text};
}
''';

const _unarySseModuleSource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';

part 'example.g.dart';

@Module(controllers: [EventsController])
final class AppModule {
  const AppModule();
}

@Controller('events')
final class EventsController {
  @RpcMethod(path: RestMapping.sse('/events'))
  Future<void> watch() async {}
}
''';

const _jsonBytesOutputModuleSource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';

part 'example.g.dart';

final class FastDto implements RpcJsonBytes {
  const FastDto(this.id);

  final int id;

  factory FastDto.fromJson(Map<String, dynamic> json) =>
      FastDto(json['id'] as int);

  Map<String, Object?> toJson() => {'id': id};

  @override
  List<int> toJsonBytes() =>
      (RpcJsonWriter()..writeRaw('{"id":')..writeInt(id)..writeRaw('}'))
          .takeBytes();
}

final class PlainDto {
  const PlainDto(this.id);

  final int id;

  factory PlainDto.fromJson(Map<String, dynamic> json) =>
      PlainDto(json['id'] as int);

  Map<String, Object?> toJson() => {'id': id};
}

@Module(controllers: [ItemsController])
final class AppModule {
  const AppModule();
}

@Controller('items')
final class ItemsController {
  @RpcMethod(path: RestMapping.get('/fast'))
  FastDto fast() => const FastDto(1);

  @RpcMethod(path: RestMapping.get('/plain'))
  Future<PlainDto> plain() async => const PlainDto(2);
}
''';

const _scalarAndVoidOutputModuleSource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';

part 'example.g.dart';

@Module(controllers: [StatusController])
final class AppModule {
  const AppModule();
}

@Controller('status')
final class StatusController {
  @RpcMethod(path: RestMapping.get('/greeting'))
  String greeting() => 'hello';

  @RpcMethod(path: RestMapping.delete('/status'))
  void clear() {}

  @RpcMethod()
  Future<void> clearLater() async {}
}
''';

const _streamJsonRestModuleSource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';

part 'example.g.dart';

@Module(controllers: [EventsController])
final class AppModule {
  const AppModule();
}

@Controller('events')
final class EventsController {
  @RpcMethod(path: RestMapping.get('/events'))
  Stream<String> watch() => const Stream.empty();
}
''';

const _futureStreamModuleSource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';

part 'example.g.dart';

@Module(controllers: [EventsController])
final class AppModule {
  const AppModule();
}

@Controller('events')
final class EventsController {
  @RpcMethod()
  Future<Stream<String>> watch() async => const Stream.empty();
}
''';

const _streamShapeModuleSource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';

part 'example.g.dart';

@Module(controllers: [EventsController])
final class AppModule {
  const AppModule();
}

@Controller('events')
final class EventsController {
  @RpcMethod()
  RETURN_TYPE watch() => throw UnimplementedError();
}

final class MessageDto {
  const MessageDto();

  factory MessageDto.fromJson(Object? json) => const MessageDto();

  Map<String, Object?> toJson() => const {};
}
''';

const _inheritedStreamCodecModuleSource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';

part 'example.g.dart';

@Module(controllers: [EventsController])
final class AppModule {
  const AppModule();
}

@Controller('events')
final class EventsController {
  @RpcMethod()
  Stream<MessageDto> watch() => const Stream.empty();
}

mixin GeneratedJsonCodec {
  Map<String, Object?> toJson() => const {};
}

final class MessageDto with GeneratedJsonCodec {
  const MessageDto();

  factory MessageDto.fromJson(Object? json) => const MessageDto();
}
''';

const _sseBodyBindingModuleSource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';

part 'example.g.dart';

@Module(controllers: [EventsController])
final class AppModule {
  const AppModule();
}

@Controller('events')
final class EventsController {
  @RpcMethod(path: RestMapping.sse('/events'))
  Stream<MessageDto> watch(
    @RpcInput(
      binding: RpcInputBinding(
        body: [RpcInputField('filter')],
      ),
    )
    WatchInput input,
  ) => const Stream.empty();
}

final class WatchInput {
  const WatchInput({required this.filter});

  factory WatchInput.fromJson(Object? json) => const WatchInput(filter: '');

  final String filter;

  Map<String, Object?> toJson() => {'filter': filter};
}

final class MessageDto {
  const MessageDto();

  factory MessageDto.fromJson(Object? json) => const MessageDto();

  Map<String, Object?> toJson() => const {};
}
''';

const _validRpcModuleSource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';

part 'example.g.dart';

@Module(controllers: [UserController], providers: [UserService])
final class AppModule {
  const AppModule();
}

final class UserService {
  UserResponseDto getById(String id) => UserResponseDto(id: id, name: 'Ada');
}

@Controller('user')
final class UserController {
  UserController(this.userService);

  final UserService userService;

  @RpcMethod(name: 'getById')
  Future<UserResponseDto> getById(
    RpcContext context,
    @RpcInput() GetUserDto input,
  ) async {
    return userService.getById(input.id);
  }

  @RpcMethod(name: 'status')
  UserStatusDto status() {
    return const UserStatusDto(status: 'ready');
  }
}

final class GetUserDto {
  const GetUserDto({required this.id});

  factory GetUserDto.fromJson(Object? json) {
    final object = expectJsonObject(json, context: 'GetUserDto');
    return GetUserDto(
      id: expectStringField(object, 'id', nonEmpty: true),
    );
  }

  final String id;

  JsonObject toJson() => {'id': id};
}

final class UserResponseDto {
  const UserResponseDto({required this.id, required this.name});

  factory UserResponseDto.fromJson(Object? json) {
    final object = expectJsonObject(json, context: 'UserResponseDto');
    return UserResponseDto(
      id: expectStringField(object, 'id', nonEmpty: true),
      name: expectStringField(object, 'name', nonEmpty: true),
    );
  }

  final String id;
  final String name;

  JsonObject toJson() => {'id': id, 'name': name};
}

final class UserStatusDto {
  const UserStatusDto({required this.status});

  factory UserStatusDto.fromJson(Object? json) {
    final object = expectJsonObject(json, context: 'UserStatusDto');
    return UserStatusDto(
      status: expectStringField(object, 'status', nonEmpty: true),
    );
  }

  final String status;

  JsonObject toJson() => {'status': status};
}
''';

const _guardedRpcModuleSource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';

part 'example.g.dart';

@Module(
  controllers: [UserController],
  providers: [UserService, AuthGuard, UserReadGuard],
)
final class AppModule {
  const AppModule();
}

final class UserService {
  UserResponseDto getById(String id) => UserResponseDto(id: id, name: 'Ada');
}

final class AuthGuard implements RpcGuard {
  @override
  Future<void> canActivate(RpcGuardContext context) async {}
}

final class UserReadGuard implements RpcGuard {
  UserReadGuard(this.userService);

  final UserService userService;

  @override
  Future<void> canActivate(RpcGuardContext context) async {
    userService.getById('guard');
  }
}

@RpcMetadata('permissions')
final class RequirePermissions {
  const RequirePermissions({this.anyOf, this.allOf})
    : assert((anyOf == null) != (allOf == null));

  final List<String>? anyOf;
  final List<String>? allOf;
}

@BearerAuth(guard: AuthGuard)
@UseGuards([AuthGuard])
@RequirePermissions(allOf: ['tenant.active'])
@Controller('user')
final class UserController {
  UserController(this.userService);

  final UserService userService;

  @UseGuards([UserReadGuard])
  @RequirePermissions(anyOf: ['user.read', 'user.admin'])
  @RpcMethod(name: 'getById', path: RestMapping.get('/users/:id'))
  Future<UserResponseDto> getById(
    RpcContext context,
    @RpcInput() GetUserDto input,
  ) async {
    return userService.getById(input.id);
  }
}

final class GetUserDto {
  const GetUserDto({required this.id});

  factory GetUserDto.fromJson(Object? json) {
    final object = expectJsonObject(json, context: 'GetUserDto');
    return GetUserDto(
      id: expectStringField(object, 'id', nonEmpty: true),
    );
  }

  final String id;

  JsonObject toJson() => {'id': id};
}

final class UserResponseDto {
  const UserResponseDto({required this.id, required this.name});

  factory UserResponseDto.fromJson(Object? json) {
    final object = expectJsonObject(json, context: 'UserResponseDto');
    return UserResponseDto(
      id: expectStringField(object, 'id', nonEmpty: true),
      name: expectStringField(object, 'name', nonEmpty: true),
    );
  }

  final String id;
  final String name;

  JsonObject toJson() => {'id': id, 'name': name};
}
''';

const _globalGuardSource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';

part 'example.g.dart';

@Module(imports: [AuthCoreModule, UserModule])
final class AppModule {
  const AppModule();
}

@Module(global: true, providers: [AuthGuard], exports: [AuthGuard])
final class AuthCoreModule {
  const AuthCoreModule();
}

@Module(controllers: [UserController])
final class UserModule {
  const UserModule();
}

final class AuthGuard implements RpcGuard {
  @override
  Future<void> canActivate(RpcGuardContext context) async {}
}

@Controller('user')
final class UserController {
  @UseGuards([AuthGuard])
  @RpcMethod(name: 'status')
  String status() => 'ready';
}
''';

const _missingGuardProviderSource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';

part 'example.g.dart';

@Module(controllers: [UserController], providers: [UserService])
final class AppModule {
  const AppModule();
}

final class UserService {}

final class AuthGuard implements RpcGuard {
  @override
  Future<void> canActivate(RpcGuardContext context) async {}
}

@UseGuards([AuthGuard])
@Controller('user')
final class UserController {
  UserController(this.userService);

  final UserService userService;

  @RpcMethod(name: 'status')
  String status() => 'ready';
}
''';

const _validRestMetadataSource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';

part 'example.g.dart';

@Module(controllers: [UserController], providers: [UserService])
final class AppModule {
  const AppModule();
}

final class UserService {
  UserResponseDto getById(String id) => UserResponseDto(id: id, name: 'Ada');
}

@Controller('user')
final class UserController {
  UserController(this.userService);

  final UserService userService;

  @RpcMethod(name: 'getById')
  Future<UserResponseDto> getById(
    RpcContext context,
    @RpcInput() GetUserDto input,
  ) async {
    return userService.getById(input.id);
  }

  @RpcMethod(
    name: 'findBySlug',
    path: RestMapping.get('/users/:id'),
    description: 'Find a user by route-bound id.',
    tags: ['user', 'lookup'],
  )
  Future<UserResponseDto> findBySlug(
    RpcContext context,
    @PathParam() String id,
    @QueryParam('include') String view,
  ) async {
    return userService.getById(id);
  }
}

final class GetUserDto {
  const GetUserDto({required this.id});

  factory GetUserDto.fromJson(Object? json) {
    final object = expectJsonObject(json, context: 'GetUserDto');
    return GetUserDto(
      id: expectStringField(object, 'id', nonEmpty: true),
    );
  }

  final String id;

  JsonObject toJson() => {'id': id};
}

final class UserResponseDto {
  const UserResponseDto({required this.id, required this.name});

  factory UserResponseDto.fromJson(Object? json) {
    final object = expectJsonObject(json, context: 'UserResponseDto');
    return UserResponseDto(
      id: expectStringField(object, 'id', nonEmpty: true),
      name: expectStringField(object, 'name', nonEmpty: true),
    );
  }

  final String id;
  final String name;

  JsonObject toJson() => {'id': id, 'name': name};
}
''';

const _splitContractModuleSource = r'''
library example;

import 'package:a/contracts.dart';
import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';

part 'example.g.dart';

@Module(controllers: [UserController], providers: [UserService])
final class AppModule {
  const AppModule();
}

final class UserService {
  UserResponseDto getById(String id) => UserResponseDto(id: id, name: 'Ada');
}

@Controller('user')
final class UserController {
  UserController(this.userService);

  final UserService userService;

  @RpcMethod(name: 'getById')
  Future<UserResponseDto> getById(
    RpcContext context,
    @RpcInput() GetUserDto input,
  ) async {
    return userService.getById(input.id);
  }
}
''';

const _splitContractDtoSource = r'''
library contracts;

import 'package:dart_orpc_core/dart_orpc_core.dart';

final class GetUserDto {
  const GetUserDto({required this.id});

  factory GetUserDto.fromJson(Object? json) {
    final object = expectJsonObject(json, context: 'GetUserDto');
    return GetUserDto(
      id: expectStringField(object, 'id', nonEmpty: true),
    );
  }

  final String id;

  JsonObject toJson() => {'id': id};
}

final class UserResponseDto {
  const UserResponseDto({required this.id, required this.name});

  factory UserResponseDto.fromJson(Object? json) {
    final object = expectJsonObject(json, context: 'UserResponseDto');
    return UserResponseDto(
      id: expectStringField(object, 'id', nonEmpty: true),
      name: expectStringField(object, 'name', nonEmpty: true),
    );
  }

  final String id;
  final String name;

  JsonObject toJson() => {'id': id, 'name': name};
}
''';

const _sharedRpcAndRestGetSource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';

part 'example.g.dart';

@Module(controllers: [UserController], providers: [UserService])
final class AppModule {
  const AppModule();
}

final class UserService {
  UserResponseDto getById(String id, {String? include, String? tenantId}) =>
      UserResponseDto(
        id: id,
        name: tenantId == 'compact-tenant'
            ? 'Scoped Ada'
            : include == 'compact'
            ? 'Ada'
            : 'Ada Lovelace',
      );
}

@Controller('user')
final class UserController {
  UserController(this.userService);

  final UserService userService;

  @RpcMethod(
    name: 'getById',
    path: RestMapping.get('/users/:userId'),
    description: 'Resolve a user by id from a shared contract.',
    tags: ['user'],
  )
  Future<UserResponseDto> getById(
    RpcContext context,
    @RpcInput() GetUserDto input,
  ) async {
    return userService.getById(
      input.id,
      include: input.include,
      tenantId: input.tenantId,
    );
  }
}

final class GetUserDto {
  const GetUserDto({required this.id, this.include, this.tenantId});

  factory GetUserDto.fromJson(Object? json) {
    final object = expectJsonObject(json, context: 'GetUserDto');
    return GetUserDto(
      id: expectStringField(object, 'id', nonEmpty: true),
      include: object['include'] as String?,
      tenantId: object['tenantId'] as String?,
    );
  }

  @FromPath('userId')
  final String id;
  @FromQuery('view')
  final String? include;
  @FromHeader('x-tenant-id')
  final String? tenantId;

  JsonObject toJson() {
    final json = <String, Object?>{'id': id};
    if (include != null) {
      json['include'] = include;
    }
    if (tenantId != null) {
      json['tenantId'] = tenantId;
    }
    return json;
  }
}

final class UserResponseDto {
  const UserResponseDto({required this.id, required this.name});

  factory UserResponseDto.fromJson(Object? json) {
    final object = expectJsonObject(json, context: 'UserResponseDto');
    return UserResponseDto(
      id: expectStringField(object, 'id', nonEmpty: true),
      name: expectStringField(object, 'name', nonEmpty: true),
    );
  }

  final String id;
  final String name;

  JsonObject toJson() => {'id': id, 'name': name};
}
''';

const _sharedRpcAndRestBodySource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';

part 'example.g.dart';

@Module(controllers: [UserController], providers: [UserService])
final class AppModule {
  const AppModule();
}

final class UserService {
  UserResponseDto updateUser(UpdateUserDto input) => UserResponseDto(
        id: input.id,
        name: input.tenantId == null ? input.name : '${input.name} (${input.tenantId})',
      );
}

@Controller('user')
final class UserController {
  UserController(this.userService);

  final UserService userService;

  @RpcMethod(
    name: 'update',
    path: RestMapping.post('/users/:userId'),
  )
  Future<UserResponseDto> update(
    RpcContext context,
    @RpcInput(
      binding: RpcInputBinding<UpdateUserDto>(
        path: [RpcInputField('id', 'userId')],
        headers: [RpcInputField('tenantId', 'x-tenant-id')],
        body: [UpdateUserDtoFields.name],
      ),
    )
    UpdateUserDto input,
  ) async {
    return userService.updateUser(input);
  }
}

final class UpdateUserDto {
  const UpdateUserDto({required this.id, required this.name, this.tenantId});

  factory UpdateUserDto.fromJson(Object? json) {
    final object = expectJsonObject(json, context: 'UpdateUserDto');
    return UpdateUserDto(
      id: expectStringField(object, 'id', nonEmpty: true),
      name: expectStringField(object, 'name', nonEmpty: true),
      tenantId: object['tenantId'] as String?,
    );
  }

  final String id;
  final String name;
  final String? tenantId;

  JsonObject toJson() {
    final json = <String, Object?>{'id': id, 'name': name};
    if (tenantId != null) {
      json['tenantId'] = tenantId;
    }
    return json;
  }
}

final class UserResponseDto {
  const UserResponseDto({required this.id, required this.name});

  factory UserResponseDto.fromJson(Object? json) {
    final object = expectJsonObject(json, context: 'UserResponseDto');
    return UserResponseDto(
      id: expectStringField(object, 'id', nonEmpty: true),
      name: expectStringField(object, 'name', nonEmpty: true),
    );
  }

  final String id;
  final String name;

  JsonObject toJson() => {'id': id, 'name': name};
}
''';

const _nestedModuleSource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';

part 'example.g.dart';

@Module(imports: [UserModule], controllers: [AdminController])
final class AppModule {
  const AppModule();
}

@Module(
  controllers: [UserController],
  providers: [UserService],
  exports: [UserService],
)
final class UserModule {
  const UserModule();
}

final class UserService {
  UserResponseDto getById(String id) => UserResponseDto(id: id, name: 'Ada');
}

@Controller('user')
final class UserController {
  UserController(this.userService);

  final UserService userService;

  @RpcMethod(name: 'getById')
  Future<UserResponseDto> getById(
    RpcContext context,
    @RpcInput() GetUserDto input,
  ) async {
    return userService.getById(input.id);
  }
}

@Controller('admin')
final class AdminController {
  AdminController(this.userService);

  final UserService userService;

  @RpcMethod(name: 'lookup')
  Future<UserResponseDto> lookup(
    RpcContext context,
    @RpcInput() GetUserDto input,
  ) async {
    return userService.getById(input.id);
  }
}

final class GetUserDto {
  const GetUserDto({required this.id});

  factory GetUserDto.fromJson(Object? json) {
    final object = expectJsonObject(json, context: 'GetUserDto');
    return GetUserDto(
      id: expectStringField(object, 'id', nonEmpty: true),
    );
  }

  final String id;

  JsonObject toJson() => {'id': id};
}

final class UserResponseDto {
  const UserResponseDto({required this.id, required this.name});

  factory UserResponseDto.fromJson(Object? json) {
    final object = expectJsonObject(json, context: 'UserResponseDto');
    return UserResponseDto(
      id: expectStringField(object, 'id', nonEmpty: true),
      name: expectStringField(object, 'name', nonEmpty: true),
    );
  }

  final String id;
  final String name;

  JsonObject toJson() => {'id': id, 'name': name};
}
''';

const _reExportedModuleSource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';

part 'example.g.dart';

@Module(imports: [ApiModule], controllers: [AdminController])
final class AppModule {
  const AppModule();
}

@Module(imports: [UserModule], exports: [UserModule])
final class ApiModule {
  const ApiModule();
}

@Module(providers: [UserService], exports: [UserService])
final class UserModule {
  const UserModule();
}

final class UserService {
  UserResponseDto getById(String id) => UserResponseDto(id: id, name: 'Ada');
}

@Controller('admin')
final class AdminController {
  AdminController(this.userService);

  final UserService userService;

  @RpcMethod(name: 'lookup')
  Future<UserResponseDto> lookup(
    RpcContext context,
    @RpcInput() GetUserDto input,
  ) async {
    return userService.getById(input.id);
  }
}

final class GetUserDto {
  const GetUserDto({required this.id});

  factory GetUserDto.fromJson(Object? json) {
    final object = expectJsonObject(json, context: 'GetUserDto');
    return GetUserDto(
      id: expectStringField(object, 'id', nonEmpty: true),
    );
  }

  final String id;

  JsonObject toJson() => {'id': id};
}

final class UserResponseDto {
  const UserResponseDto({required this.id, required this.name});

  factory UserResponseDto.fromJson(Object? json) {
    final object = expectJsonObject(json, context: 'UserResponseDto');
    return UserResponseDto(
      id: expectStringField(object, 'id', nonEmpty: true),
      name: expectStringField(object, 'name', nonEmpty: true),
    );
  }

  final String id;
  final String name;

  JsonObject toJson() => {'id': id, 'name': name};
}
''';

const _importingModuleSource = r'''
library example;

import 'api_module.dart';
import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';

part 'example.g.dart';

@Module(imports: [ApiModule])
final class AppModule {
  const AppModule();
}
''';

const _importedApiModuleSource = r'''
library api_module;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';

@Module(controllers: [UserController], providers: [UserService])
final class ApiModule {
  const ApiModule();
}

final class UserService {
  UserResponseDto getById(String id) => UserResponseDto(id: id, name: 'Ada');
}

@Controller('user')
final class UserController {
  UserController(this.userService);

  final UserService userService;

  @RpcMethod(name: 'getById')
  Future<UserResponseDto> getById(
    RpcContext context,
    @RpcInput() GetUserDto input,
  ) async {
    return userService.getById(input.id);
  }
}

final class GetUserDto {
  const GetUserDto({required this.id});

  factory GetUserDto.fromJson(Object? json) {
    final object = expectJsonObject(json, context: 'GetUserDto');
    return GetUserDto(
      id: expectStringField(object, 'id', nonEmpty: true),
    );
  }

  final String id;

  JsonObject toJson() => {'id': id};
}

final class UserResponseDto {
  const UserResponseDto({required this.id, required this.name});

  factory UserResponseDto.fromJson(Object? json) {
    final object = expectJsonObject(json, context: 'UserResponseDto');
    return UserResponseDto(
      id: expectStringField(object, 'id', nonEmpty: true),
      name: expectStringField(object, 'name', nonEmpty: true),
    );
  }

  final String id;
  final String name;

  JsonObject toJson() => {'id': id, 'name': name};
}
''';

const _missingProviderDependencySource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';

part 'example.g.dart';

@Module(providers: [UserService])
final class AppModule {
  const AppModule();
}

final class MissingDependency {}

final class UserService {
  UserService(this.dependency);

  final MissingDependency dependency;
}
''';

const _providerCycleSource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';

part 'example.g.dart';

@Module(providers: [FirstService, SecondService])
final class AppModule {
  const AppModule();
}

final class FirstService {
  FirstService(this.second);

  final SecondService second;
}

final class SecondService {
  SecondService(this.first);

  final FirstService first;
}
''';

const _constructorFactoryBindingsSource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';

part 'example.g.dart';

@Module(
  providers: [Report],
  bindings: [
    RpcProviderBinding.useFactory(provide: Clock, factory: Clock.system),
    RpcProviderBinding.useFactory(provide: Ledger, factory: Ledger.new),
  ],
)
final class AppModule {
  const AppModule();
}

final class Clock {
  const Clock._();

  factory Clock.system() => const Clock._();
}

final class Ledger {
  const Ledger(this.clock);

  final Clock clock;
}

final class Report {
  const Report(this.ledger);

  final Ledger ledger;
}
''';

const _providerBindingsSource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';

part 'example.g.dart';

@Module(
  providers: [RepositoryService, OptionalService],
  bindings: [
    RpcProviderBinding.useClass(
      provide: UserRepository,
      useClass: MemoryUserRepository,
    ),
    RpcProviderBinding.useClass(
      provide: GenericRepository<int>,
      useClass: MemoryGenericRepository,
    ),
    RpcProviderBinding.useFactory(
      provide: SearchClient,
      factory: createSearchClient,
    ),
  ],
)
final class AppModule {
  const AppModule();
}

abstract interface class UserRepository {}

final class MemoryUserRepository implements UserRepository {}

abstract interface class GenericRepository<T> {}

final class MemoryGenericRepository implements GenericRepository<int> {}

final class SearchClient {
  const SearchClient(this.repository);

  final UserRepository repository;
}

SearchClient createSearchClient(UserRepository repository) =>
    SearchClient(repository);

final class RepositoryService {
  const RepositoryService(
    this.repository, {
    SearchClient? searchClient,
  });

  final UserRepository repository;
}

final class OptionalService {
  const OptionalService({Logger? logger});
}

final class Logger {}
''';

const _abstractProviderBindingSource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';

@Module(
  bindings: [
    RpcProviderBinding.useClass(
      provide: UserRepository,
      useClass: MemoryUserRepository,
    ),
  ],
)
final class AppModule {
  const AppModule();
}

abstract interface class UserRepository {}

abstract class MemoryUserRepository implements UserRepository {}
''';

const _privateProviderSource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';

@Module(providers: [_PrivateService])
final class AppModule {
  const AppModule();
}

final class _PrivateService {}
''';

const _globalModuleSource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';

part 'example.g.dart';

@Module(imports: [PlatformModule, TodoModule])
final class AppModule {
  const AppModule();
}

@Module(global: true, providers: [Database], exports: [Database])
final class PlatformModule {
  const PlatformModule();
}

@Module(providers: [TodoService], controllers: [TodoController])
final class TodoModule {
  const TodoModule();
}

final class Database {
  const Database();
}

final class TodoService {
  TodoService(this.database);

  final Database database;
}

@Controller('todo')
final class TodoController {
  TodoController(this.todoService);

  final TodoService todoService;

  @RpcMethod(name: 'list')
  void list() {}
}
''';

const _privateGlobalProviderSource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';

part 'example.g.dart';

@Module(imports: [PlatformModule, TodoModule])
final class AppModule {
  const AppModule();
}

@Module(global: true, providers: [PrivateStore])
final class PlatformModule {
  const PlatformModule();
}

@Module(providers: [TodoService])
final class TodoModule {
  const TodoModule();
}

final class PrivateStore {
  const PrivateStore();
}

final class TodoService {
  TodoService(this.store);

  final PrivateStore store;
}
''';

const _duplicateGlobalProviderSource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';

part 'example.g.dart';

@Module(imports: [FirstModule, SecondModule])
final class AppModule {
  const AppModule();
}

@Module(global: true, providers: [Database], exports: [Database])
final class FirstModule {
  const FirstModule();
}

@Module(global: true, providers: [Database], exports: [Database])
final class SecondModule {
  const SecondModule();
}

final class Database {
  const Database();
}
''';

const _privateGlobalShadowSource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';

part 'example.g.dart';

@Module(imports: [SharedModule, FeatureModule])
final class AppModule {
  const AppModule();
}

@Module(global: true, providers: [Database], exports: [Database])
final class SharedModule {
  const SharedModule();
}

@Module(global: true, providers: [Database])
final class FeatureModule {
  const FeatureModule();
}

final class Database {
  const Database();
}
''';

const _transitiveClientCompositionSource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';

part 'example.g.dart';

@Module(imports: [ApiModule])
final class AppModule {
  const AppModule();
}

@Module(imports: [UserModule])
final class ApiModule {
  const ApiModule();
}

@Module(
  controllers: [UserController],
  providers: [UserService],
  exports: [UserService],
)
final class UserModule {
  const UserModule();
}

final class UserService {
  UserResponseDto getById(String id) => UserResponseDto(id: id, name: 'Ada');
}

@Controller('user')
final class UserController {
  UserController(this.userService);

  final UserService userService;

  @RpcMethod(name: 'getById')
  Future<UserResponseDto> getById(
    RpcContext context,
    @RpcInput() GetUserDto input,
  ) async {
    return userService.getById(input.id);
  }
}

final class GetUserDto {
  const GetUserDto({required this.id});

  factory GetUserDto.fromJson(Object? json) {
    final object = expectJsonObject(json, context: 'GetUserDto');
    return GetUserDto(
      id: expectStringField(object, 'id', nonEmpty: true),
    );
  }

  final String id;

  JsonObject toJson() => {'id': id};
}

final class UserResponseDto {
  const UserResponseDto({required this.id, required this.name});

  factory UserResponseDto.fromJson(Object? json) {
    final object = expectJsonObject(json, context: 'UserResponseDto');
    return UserResponseDto(
      id: expectStringField(object, 'id', nonEmpty: true),
      name: expectStringField(object, 'name', nonEmpty: true),
    );
  }

  final String id;
  final String name;

  JsonObject toJson() => {'id': id, 'name': name};
}
''';

const _invalidImportedModuleSource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';

part 'example.g.dart';

@Module(imports: [NotAModule])
final class AppModule {
  const AppModule();
}

final class NotAModule {
  const NotAModule();
}
''';

const _unknownExportSource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';

part 'example.g.dart';

@Module(exports: [UserService])
final class AppModule {
  const AppModule();
}

final class UserService {
  const UserService();
}
''';

const _circularModuleImportsSource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';

part 'example.g.dart';

@Module(imports: [UserModule])
final class AppModule {
  const AppModule();
}

@Module(imports: [AppModule])
final class UserModule {
  const UserModule();
}
''';

const _mixedRpcInputAndRestParamsSource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';

part 'example.g.dart';

@Module(controllers: [UserController])
final class AppModule {
  const AppModule();
}

@Controller('user')
final class UserController {
  @RpcMethod(path: RestMapping.get('/users/:id'))
  UserResponseDto getById(
    RpcContext context,
    @RpcInput() GetUserDto input,
    @PathParam() String id,
  ) {
    return UserResponseDto(id: id);
  }
}

final class GetUserDto {
  const GetUserDto({required this.id});

  factory GetUserDto.fromJson(Object? json) {
    final object = expectJsonObject(json, context: 'GetUserDto');
    return GetUserDto(id: expectStringField(object, 'id'));
  }

  final String id;

  JsonObject toJson() => {'id': id};
}

final class UserResponseDto {
  const UserResponseDto({required this.id});

  factory UserResponseDto.fromJson(Object? json) {
    final object = expectJsonObject(json, context: 'UserResponseDto');
    return UserResponseDto(id: expectStringField(object, 'id'));
  }

  final String id;

  JsonObject toJson() => {'id': id};
}
''';

const _multipleBodyParametersSource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';

part 'example.g.dart';

@Module(controllers: [UserController])
final class AppModule {
  const AppModule();
}

@Controller('user')
final class UserController {
  @RpcMethod(path: RestMapping.post('/users'))
  void updateUser(
    @Body() UpdateUserDto body,
    @Body() AuditDto audit,
  ) {}
}

final class UpdateUserDto {
  const UpdateUserDto();
}

final class AuditDto {
  const AuditDto();
}
''';

const _missingPathBindingSource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';

part 'example.g.dart';

@Module(controllers: [UserController])
final class AppModule {
  const AppModule();
}

@Controller('user')
final class UserController {
  @RpcMethod(path: RestMapping.get('/users/:id'))
  void getById(@QueryParam() String filter) {}
}
''';

const _unknownPathBindingSource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';

part 'example.g.dart';

@Module(controllers: [UserController])
final class AppModule {
  const AppModule();
}

@Controller('user')
final class UserController {
  @RpcMethod(path: RestMapping.get('/users/:id'))
  void getById(@PathParam('slug') String id) {}
}
''';

const _restSourceWithoutRestMappingSource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';

part 'example.g.dart';

@Module(controllers: [UserController])
final class AppModule {
  const AppModule();
}

@Controller('user')
final class UserController {
  @RpcMethod()
  void getById(@PathParam() String id) {}
}
''';

const _duplicateQueryWireNamesSource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';

part 'example.g.dart';

@Module(controllers: [UserController])
final class AppModule {
  const AppModule();
}

@Controller('user')
final class UserController {
  @RpcMethod(path: RestMapping.get('/users'))
  void search(
    @QueryParam('include') String first,
    @QueryParam('include') String second,
  ) {}
}
''';

/// [source] with `@JsonKey(name: 'renamed_key')` on the field that
/// [annotation] binds.
String _withRenamedJsonKey(String source, String annotation) {
  const import = "import 'package:dart_orpc_core/dart_orpc_core.dart';\n";
  final marker = '  $annotation\n';
  expect(source, contains(import));
  expect(marker.allMatches(source), hasLength(1));
  return source
      .replaceFirst(
        import,
        "${import}import 'package:json_annotation/json_annotation.dart';\n",
      )
      .replaceFirst(marker, "  @JsonKey(name: 'renamed_key')\n$marker");
}

/// The parameters between `{` and `})` after [signature], one per entry,
/// whitespace-normalized.
List<String> _parameterList(String output, String signature) {
  final start = output.indexOf(signature);
  expect(start, isNot(-1), reason: 'missing $signature');
  final from = start + signature.length;
  final end = output.indexOf('})', from);
  return output
      .substring(from, end)
      .split(RegExp(r',\s*(?![^<(]*[>)])'))
      .map((parameter) => parameter.replaceAll(RegExp(r'\s+'), ' ').trim())
      .where((parameter) => parameter.isNotEmpty)
      .toList();
}

const _diamondImportModuleSource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';

final class SharedService {
  String ping() => 'pong';
}

@Controller('shared')
final class SharedController {
  SharedController(this.sharedService);

  final SharedService sharedService;

  @RpcMethod(name: 'ping')
  String ping() => sharedService.ping();
}

@Module(
  controllers: [SharedController],
  providers: [SharedService],
  exports: [SharedService],
)
final class SharedModule {
  const SharedModule();
}

final class FeatureService {
  FeatureService(this.sharedService);

  final SharedService sharedService;
}

@Controller('feature')
final class FeatureController {
  FeatureController(this.featureService);

  final FeatureService featureService;

  @RpcMethod(name: 'echo')
  String echo() => featureService.sharedService.ping();
}

@Module(
  imports: [SharedModule],
  controllers: [FeatureController],
  providers: [FeatureService],
)
final class FeatureModule {
  const FeatureModule();
}

@Module(imports: [SharedModule, FeatureModule])
final class AppModule {
  const AppModule();
}
''';

/// Collects the string interpolations of generated code, which writes none.
final class _InterpolationFinder extends RecursiveAstVisitor<void> {
  _InterpolationFinder(this.found);

  final List<String> found;

  @override
  void visitStringInterpolation(StringInterpolation node) =>
      found.add(node.toSource());
}
