import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:dart_orpc_openapi/dart_orpc_openapi.dart';
import 'package:test/test.dart';

void main() {
  group('Given procedures with bearer and API key requirements', () {
    late JsonObject document;

    setUp(() {
      document = createOpenApiDocument(
        title: 'API',
        procedures: ProcedureMetadataRegistry(const [
          ProcedureMetadata(
            rpcMethod: 'partner.sync',
            controllerNamespace: 'partner',
            methodName: 'sync',
            outputTypeCode: 'void',
            path: RestProcedureMetadata(method: 'POST', path: '/sync'),
            securityRequirements: [
              ProcedureSecurityRequirement('bearerAuth'),
              ProcedureSecurityRequirement.apiKey(
                'partnerKey',
                header: 'x-partner-key',
              ),
            ],
          ),
        ]),
      );
    });

    test('When documented Then each scheme is described', () {
      final components = document['components']! as JsonObject;

      expect(components['securitySchemes'], {
        'bearerAuth': {
          'type': 'http',
          'scheme': 'bearer',
          'bearerFormat': 'JWT',
        },
        'partnerKey': {
          'type': 'apiKey',
          'in': 'header',
          'name': 'x-partner-key',
        },
      });
    });

    test('When documented Then the operation requires both schemes', () {
      final paths = document['paths']! as JsonObject;
      final operation = (paths['/sync']! as JsonObject)['post']! as JsonObject;

      expect(operation['security'], [
        {'bearerAuth': <String>[], 'partnerKey': <String>[]},
      ]);
    });
  });
}
