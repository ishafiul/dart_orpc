import 'dart:collection';

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';
import 'package:test/test.dart';

void main() {
  group('Given the public annotation types', () {
    test(
      'When constructing a Module then it stores imports, controllers, providers, and exports',
      () {
        const module = Module(
          imports: [Uri],
          controllers: [String],
          providers: [int],
          bindings: [
            RpcProviderBinding.useClass(provide: Set, useClass: HashSet),
            RpcProviderBinding.useFactory(provide: List, factory: _createList),
          ],
          exports: [double],
        );

        expect(module.imports, [Uri]);
        expect(module.controllers, [String]);
        expect(module.providers, [int]);
        expect(module.bindings, hasLength(2));
        expect(module.bindings.first.useClass, HashSet);
        expect(module.bindings.last.factory, _createList);
        expect(module.exports, [double]);
        expect(module.global, isFalse);
      },
    );

    test(
      'When constructing a global Module then it stores global visibility',
      () {
        const module = Module(global: true);

        expect(module.global, isTrue);
      },
    );

    test('When constructing a Controller then it stores the namespace', () {
      const controller = Controller('user');

      expect(controller.namespace, 'user');
    });

    test('When constructing UseGuards then it stores the guard types', () {
      const useGuards = UseGuards([String, int]);

      expect(useGuards.guards, [String, int]);
    });

    test(
      'When constructing BearerAuth then it creates the security marker',
      () {
        const bearerAuth = BearerAuth(guard: String);

        expect(bearerAuth, isA<BearerAuth>());
        expect(bearerAuth.guard, String);
      },
    );

    test(
      'When constructing RpcMetadata then it stores the custom metadata key',
      () {
        const metadata = RpcMetadata('permissions');

        expect(metadata.key, 'permissions');
      },
    );

    test('When constructing an RpcMethod then it stores the optional name', () {
      const namedMethod = RpcMethod(name: 'getById');
      const unnamedMethod = RpcMethod();

      expect(namedMethod.name, 'getById');
      expect(unnamedMethod.name, isNull);
    });

    test(
      'When constructing an RpcMethod with path metadata then it stores the optional path mapping and docs fields',
      () {
        const method = RpcMethod(
          name: 'getById',
          path: RestMapping.get('users/:id'),
          description: 'Fetch a user by id.',
          tags: ['user', 'read'],
        );

        expect(method.name, 'getById');
        expect(method.path, isNotNull);
        expect(method.path!.method, 'GET');
        expect(method.path!.path, '/users/:id');
        expect(method.description, 'Fetch a user by id.');
        expect(method.tags, ['user', 'read']);
      },
    );

    test(
      'When constructing RestMapping then verb constructors normalize method and path',
      () {
        const get = RestMapping.get('users/:id');
        const post = RestMapping.post('/users');
        const put = RestMapping.put('');
        const patch = RestMapping.patch('users/:id');
        const delete = RestMapping.delete('users/:id');
        const sse = RestMapping.sse('events');
        const ssePost = RestMapping.ssePost('chat/messages');

        expect(get.method, 'GET');
        expect(get.path, '/users/:id');
        expect(post.method, 'POST');
        expect(post.path, '/users');
        expect(put.method, 'PUT');
        expect(put.path, '/');
        expect(patch.method, 'PATCH');
        expect(delete.method, 'DELETE');
        expect(sse.method, 'GET');
        expect(sse.path, '/events');
        expect(sse.isSse, isTrue);
        expect(ssePost.method, 'POST');
        expect(ssePost.path, '/chat/messages');
        expect(ssePost.isSse, isTrue);
        expect(get.isSse, isFalse);
      },
    );

    test(
      'When constructing an RpcInput then it stores optional binding details',
      () {
        const annotation = RpcInput(
          binding: RpcInputBinding(
            path: [RpcInputField('id')],
            query: [RpcInputField('include', 'view')],
            headers: [RpcInputField('tenantId', 'x-tenant-id')],
            body: [RpcInputField('name')],
          ),
        );

        expect(annotation.binding, isNotNull);
        expect(annotation.binding!.path.single.field, 'id');
        expect(annotation.binding!.query.single.name, 'view');
        expect(annotation.binding!.headers.single.name, 'x-tenant-id');
        expect(annotation.binding!.body.single.field, 'name');
      },
    );

    test(
      'When constructing REST parameter annotations then they store their optional wire names',
      () {
        const path = PathParam('id');
        const unnamedQuery = QueryParam();
        const body = Body();
        const fromPath = FromPath('userId');
        const fromQuery = FromQuery('view');
        const fromHeader = FromHeader('x-tenant-id');
        const typedField = RpcInputField<String>('id', 'userId');

        expect(path.name, 'id');
        expect(unnamedQuery.name, isNull);
        expect(body, isA<Body>());
        expect(fromPath.name, 'userId');
        expect(fromQuery.name, 'view');
        expect(fromHeader.name, 'x-tenant-id');
        expect(typedField.field, 'id');
        expect(typedField.name, 'userId');
      },
    );
  });
}

List<Object> _createList() => [];
