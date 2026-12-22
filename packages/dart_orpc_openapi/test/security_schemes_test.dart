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

  group('Given procedures with optional requirements', () {
    Object? securityOf(List<ProcedureSecurityRequirement> requirements) {
      final document = createOpenApiDocument(
        title: 'API',
        procedures: ProcedureMetadataRegistry([
          ProcedureMetadata(
            rpcMethod: 'shop.list',
            controllerNamespace: 'shop',
            methodName: 'list',
            outputTypeCode: 'void',
            securityRequirements: requirements,
          ),
        ]),
      );
      final paths = document['paths']! as JsonObject;
      final path = paths['/rpc/shop.list']! as JsonObject;
      return (path['post']! as JsonObject)['security'];
    }

    const optionalBearer = ProcedureSecurityRequirement(
      'bearerAuth',
      optional: true,
    );

    test(
      'When a scheme is optional Then an anonymous call is an alternative',
      () {
        expect(securityOf([optionalBearer]), [
          {'bearerAuth': <String>[]},
          <String, Object?>{},
        ]);
      },
    );

    test('When another scheme is required Then every alternative has it', () {
      expect(
        securityOf([
          optionalBearer,
          const ProcedureSecurityRequirement.apiKey(
            'apiKeyAuth',
            header: 'x-api-key',
          ),
        ]),
        [
          {'bearerAuth': <String>[], 'apiKeyAuth': <String>[]},
          {'apiKeyAuth': <String>[]},
        ],
      );
    });
  });
}
