import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:test/test.dart';

void main() {
  group('Given JSON utility helpers', () {
    test(
      'When expectJsonObject receives a loose map then it returns a typed map',
      () {
        final object = expectJsonObject(<Object?, Object?>{
          'id': '1',
        }, context: 'test payload');

        expect(object, {'id': '1'});
      },
    );

    test(
      'When expectJsonObject receives a non-map then it throws bad request',
      () {
        expect(
          () => expectJsonObject('invalid', context: 'test payload'),
          throwsA(
            isA<RpcException>()
                .having((error) => error.code, 'code', RpcErrorCode.badRequest)
                .having(
                  (error) => error.message,
                  'message',
                  'test payload must be a JSON object.',
                ),
          ),
        );
      },
    );

    test(
      'When normalizeJsonObject receives nested toJson values then it canonicalizes them',
      () {
        final normalized = normalizeJsonObject({
          'items': [const _NestedJsonValue(id: '1')],
        }, context: 'test payload');

        expect(normalized, {
          'items': [
            {'id': '1'},
          ],
        });
      },
    );

    test(
      'When expectNoRpcInput receives null or an empty object then it accepts the payload',
      () {
        expect(expectNoRpcInput(null, context: 'health.check'), isNull);
        expect(expectNoRpcInput(const {}, context: 'health.check'), isNull);
      },
    );

    test(
      'When expectNoRpcInput receives a non-empty payload then it throws bad request',
      () {
        expect(
          () => expectNoRpcInput({
            'unexpected': true,
          }, context: 'RPC method "health.check"'),
          throwsA(
            isA<RpcException>()
                .having((error) => error.code, 'code', RpcErrorCode.badRequest)
                .having(
                  (error) => error.message,
                  'message',
                  'RPC method "health.check" does not accept input.',
                ),
          ),
        );
      },
    );

    test(
      'When expectStringField requires a non-empty value then it rejects blanks',
      () {
        expect(
          () => expectStringField({'id': '   '}, 'id', nonEmpty: true),
          throwsA(
            isA<RpcException>().having(
              (error) => error.message,
              'message',
              'Field "id" must not be empty.',
            ),
          ),
        );
      },
    );
  });

  group('Given RpcRequest parsing', () {
    test(
      'When RpcRequest.fromJson receives a valid payload then it preserves method and input',
      () {
        final request = RpcRequest.fromJson({
          'method': 'user.getById',
          'input': {'id': '1'},
        });

        expect(request.method, 'user.getById');
        expect(request.input, {'id': '1'});
        expect(request.toJson(), {
          'method': 'user.getById',
          'input': {'id': '1'},
        });
      },
    );

    test(
      'When RpcRequest.fromJson receives a blank method then it throws bad request',
      () {
        expect(
          () => RpcRequest.fromJson({'method': '   '}),
          throwsA(
            isA<RpcException>().having(
              (error) => error.message,
              'message',
              'RPC request "method" must be a non-empty string.',
            ),
          ),
        );
      },
    );
  });

  group('Given RPC response primitives', () {
    test(
      'When serializing success and error envelopes then they match the wire format',
      () {
        const success = RpcSuccessResponse(data: {'id': '1'});
        const error = RpcErrorResponse(
          error: RpcErrorBody(code: 'NOT_FOUND', message: 'missing'),
        );

        expect(success.toJson(), {
          'data': {'id': '1'},
        });
        expect(error.toJson(), {
          'error': {'code': 'NOT_FOUND', 'message': 'missing'},
        });
      },
    );
  });

  group('Given RPC error metadata', () {
    test('When parsing known wire names then RpcErrorCode resolves them', () {
      expect(RpcErrorCode.tryParseWireName('CONFLICT'), RpcErrorCode.conflict);
      expect(RpcErrorCode.tryParseWireName('UNKNOWN'), isNull);
    });

    test(
      'When using RpcException factories then status, response, and string output stay aligned',
      () {
        final error = RpcException.notFound('User missing.');

        expect(error.statusCode, 404);
        expect(error.toResponse().toJson(), {
          'error': {'code': 'NOT_FOUND', 'message': 'User missing.'},
        });
        expect(error.toString(), 'RpcException(NOT_FOUND): User missing.');
      },
    );
  });

  group('Given error details', () {
    test(
      'When a const exception carries details then the error object includes them',
      () {
        const error = RpcException(
          code: RpcErrorCode.conflict,
          message: 'Todo exists.',
          details: {'todoId': 7},
        );

        expect(error.details, {'todoId': 7});
        expect(error.toResponse().toJson(), {
          'error': {
            'code': 'CONFLICT',
            'message': 'Todo exists.',
            'details': {'todoId': 7},
          },
        });
      },
    );

    test(
      'When details are absent or empty then the error object omits them',
      () {
        const absent = RpcErrorBody(code: 'NOT_FOUND', message: 'missing');
        const empty = RpcErrorBody(
          code: 'NOT_FOUND',
          message: 'missing',
          details: {},
        );

        expect(absent.toJson(), {'code': 'NOT_FOUND', 'message': 'missing'});
        expect(empty.toJson(), {'code': 'NOT_FOUND', 'message': 'missing'});
      },
    );

    test('When a factory receives details then the exception keeps them', () {
      const details = {'field': 'title'};
      final errors = {
        RpcErrorCode.badRequest: RpcException.badRequest('m', details: details),
        RpcErrorCode.unauthorized: RpcException.unauthorized(
          'm',
          details: details,
        ),
        RpcErrorCode.forbidden: RpcException.forbidden('m', details: details),
        RpcErrorCode.notFound: RpcException.notFound('m', details: details),
        RpcErrorCode.methodNotAllowed: RpcException.methodNotAllowed(
          'm',
          details: details,
        ),
        RpcErrorCode.conflict: RpcException.conflict('m', details: details),
        RpcErrorCode.resourceExhausted: RpcException.resourceExhausted(
          'm',
          details: details,
        ),
        RpcErrorCode.requestTimeout: RpcException.requestTimeout(
          'm',
          details: details,
        ),
        RpcErrorCode.payloadTooLarge: RpcException.payloadTooLarge(
          'm',
          details: details,
        ),
        RpcErrorCode.unavailable: RpcException.unavailable(
          'm',
          details: details,
        ),
        RpcErrorCode.deadlineExceeded: RpcException.deadlineExceeded(
          'm',
          details: details,
        ),
      };

      for (final MapEntry(key: code, value: error) in errors.entries) {
        expect(error.code, code);
        expect(error.details, {'field': 'title'});
      }
    });
  });

  group('Given RpcContext defaults', () {
    test('When using typed bindings then the key infers the value type', () {
      const tenantKey = RpcContextKey<String>('tenant');
      const missingKey = RpcContextKey<int>('missing');
      final context = RpcContext(
        headers: const {},
        bindings: const RpcContextBindings.empty().withValue(tenantKey, 'acme'),
      );

      final String tenant = context.requireBinding(tenantKey);

      expect(tenant, 'acme');
      expect(context.binding(tenantKey), 'acme');
      expect(context.binding(missingKey), isNull);
      expect(
        () => context.requireBinding(missingKey),
        throwsA(isA<StateError>()),
      );
    });

    test('When bindings merge then later request values take precedence', () {
      const tenantKey = RpcContextKey<String>('tenant');
      const traceKey = RpcContextKey<String>('trace');
      final applicationBindings = const RpcContextBindings.empty()
          .withValue(tenantKey, 'default')
          .withValue(traceKey, 'trace-1');
      final requestBindings = const RpcContextBindings.empty().withValue(
        tenantKey,
        'request',
      );

      final merged = applicationBindings.merge(requestBindings);

      expect(merged.require(tenantKey), 'request');
      expect(merged.require(traceKey), 'trace-1');
    });

    test(
      'When constructing RpcContext with only headers then it defaults to POST /rpc',
      () {
        final headers = {'accept': 'application/json'};
        final attributes = <String, Object?>{'tenant': 'acme'};
        final context = RpcContext(headers: headers, attributes: attributes);

        headers['accept'] = 'text/plain';
        attributes['tenant'] = 'changed';

        expect(context.httpMethod, 'POST');
        expect(context.path, '/rpc');
        expect(context.headers, {'accept': 'application/json'});
        expect(context.attributes, {'tenant': 'acme'});
        expect(
          () => context.attributes['tenant'] = 'changed',
          throwsUnsupportedError,
        );

        final copied = context.copyWith(
          headers: const {'authorization': 'Bearer token'},
          httpMethod: 'GET',
          path: '/events',
          attributes: const {'tenant': 'beta'},
        );
        expect(copied.headers, {'authorization': 'Bearer token'});
        expect(copied.httpMethod, 'GET');
        expect(copied.path, '/events');
        expect(copied.attributes, {'tenant': 'beta'});
      },
    );

    test(
      'When copyWith omits values then it preserves every field and cancellation signal',
      () {
        final cancellation = RpcCancellationSource();
        final context = RpcContext(
          headers: const {'x-request-id': 'one'},
          httpMethod: 'PATCH',
          path: '/items/one',
          attributes: const {'tenant': 'acme'},
          cancellation: cancellation.signal,
        );

        final copied = context.copyWith();

        expect(copied.headers, context.headers);
        expect(copied.headers, same(context.headers));
        expect(copied.httpMethod, context.httpMethod);
        expect(copied.path, context.path);
        expect(copied.attributes, context.attributes);
        expect(copied.attributes, same(context.attributes));
        expect(copied.bindings, context.bindings);
        expect(copied.cancellation, same(cancellation.signal));
      },
    );

    test(
      'When replacing context maps then copyWith snapshots caller ownership',
      () {
        final original = RpcContext(headers: const {'original': 'yes'});
        final headers = {'new': 'value'};
        final attributes = <String, Object?>{'tenant': 'new'};
        final copy = original.copyWith(
          headers: headers,
          attributes: attributes,
        );
        headers['new'] = 'changed';
        attributes['tenant'] = 'changed';
        expect(copy.headers, {'new': 'value'});
        expect(copy.attributes, {'tenant': 'new'});
        expect(() => copy.headers.clear(), throwsUnsupportedError);
        expect(() => copy.attributes.clear(), throwsUnsupportedError);
        expect(original.headers, {'original': 'yes'});
      },
    );

    test('When using the non-cancelling signal then it remains inert', () {
      expect(RpcCancellationSignal.none.isCancelled, isFalse);
      expect(RpcCancellationSignal.none.throwIfCancelled, returnsNormally);
    });
  });

  group('Given procedure custom metadata', () {
    test(
      'When custom metadata is stored then keyed lookups return the matching value maps',
      () {
        const procedure = ProcedureMetadata(
          rpcMethod: 'todo.list',
          controllerNamespace: 'todo',
          methodName: 'list',
          outputTypeCode: 'TodoListResponseDto',
          customMetadata: [
            ProcedureCustomMetadata(
              key: 'permissions',
              value: {
                'allOf': ['tenant.active'],
              },
            ),
            ProcedureCustomMetadata(
              key: 'permissions',
              value: {
                'anyOf': ['todo.read', 'todo.admin'],
              },
            ),
            ProcedureCustomMetadata(key: 'rateLimit', value: {'limit': 10}),
          ],
        );

        expect(procedure.firstMetadataValue('rateLimit'), {'limit': 10});
        expect(procedure.firstMetadataValue('missing'), isNull);
        expect(procedure.metadataValues('permissions'), [
          {
            'allOf': ['tenant.active'],
          },
          {
            'anyOf': ['todo.read', 'todo.admin'],
          },
        ]);
      },
    );

    test('When using every public factory then codes remain aligned', () {
      expect(RpcException.unauthorized('auth').code, RpcErrorCode.unauthorized);
      expect(RpcException.forbidden('denied').code, RpcErrorCode.forbidden);
      expect(RpcException.conflict('duplicate').code, RpcErrorCode.conflict);
      expect(RpcException.cancelled().code, RpcErrorCode.cancelled);
      expect(
        RpcException.resourceExhausted('full').code,
        RpcErrorCode.resourceExhausted,
      );
      expect(RpcException.internalError().code, RpcErrorCode.internalError);
    });
  });

  group('Given RpcProcedure input and output handling', () {
    final context = RpcContext(headers: const {'x-trace-id': 'trace-1'});
    const procedureMetadata = ProcedureMetadata(
      rpcMethod: 'user.echo',
      controllerNamespace: 'user',
      methodName: 'echo',
      outputTypeCode: 'String',
      guardTypes: ['AuthGuard'],
      customMetadata: [
        ProcedureCustomMetadata(
          key: 'permissions',
          value: {
            'allOf': ['tenant.active'],
          },
        ),
      ],
    );

    test(
      'When invoke succeeds then it decodes input, calls the handler, and encodes output',
      () async {
        final procedure = RpcProcedure<JsonObject, String>(
          method: 'user.echo',
          metadata: procedureMetadata,
          decodeInput: (rawInput) =>
              expectJsonObject(rawInput, context: 'user.echo input'),
          encodeOutput: (output) => {'value': output},
          handler: (receivedContext, input) async {
            expect(receivedContext.headers['x-trace-id'], 'trace-1');
            return input['id'] as String;
          },
        );

        final result = await procedure.invoke(context, {'id': '1'});

        expect(result, {'value': '1'});
      },
    );

    test(
      'When beforeInvoke is configured then it runs before the controller handler',
      () async {
        final callOrder = <String>[];
        final procedure = RpcProcedure<JsonObject, JsonObject>(
          method: 'user.guarded',
          metadata: procedureMetadata,
          decodeInput: (rawInput) =>
              expectJsonObject(rawInput, context: 'user.guarded input'),
          encodeOutput: (output) => output,
          beforeInvoke: (receivedContext, input) async {
            expect(receivedContext.headers['x-trace-id'], 'trace-1');
            expect(input['id'], '1');
            callOrder.add('beforeInvoke');
          },
          handler: (_, input) async {
            callOrder.add('handler');
            return input;
          },
        );

        final result = await procedure.invoke(context, {'id': '1'});

        expect(result, {'id': '1'});
        expect(callOrder, ['beforeInvoke', 'handler']);
      },
    );

    test(
      'When runRpcGuards is called then it executes guards in order with the resolved procedure metadata',
      () async {
        final calls = <String>[];

        await runRpcGuards(
          [_RecordingGuard(calls, 'first'), _RecordingGuard(calls, 'second')],
          rpcContext: context,
          procedure: procedureMetadata,
          input: const {'id': '1'},
        );

        expect(calls, [
          'first:user.echo:trace-1:AuthGuard:tenant.active',
          'second:user.echo:trace-1:AuthGuard:tenant.active',
        ]);
      },
    );

    test(
      'When decodeInput throws a non-RpcException then invoke wraps it as bad request',
      () async {
        final procedure = RpcProcedure<Object?, Object?>(
          method: 'user.decode',
          metadata: procedureMetadata,
          decodeInput: (_) => throw StateError('bad input'),
          encodeOutput: (output) => output,
          handler: (_, input) async => input,
        );

        await expectLater(
          () => procedure.invoke(context, {'id': '1'}),
          throwsA(
            isA<RpcException>()
                .having((error) => error.code, 'code', RpcErrorCode.badRequest)
                .having(
                  (error) => error.message,
                  'message',
                  'Failed to decode RPC input for "user.decode".',
                ),
          ),
        );
      },
    );

    test(
      'When encodeOutput throws a non-RpcException then invoke wraps it as internal error',
      () async {
        final procedure = RpcProcedure<Object?, Object?>(
          method: 'user.encode',
          metadata: procedureMetadata,
          decodeInput: (rawInput) => rawInput,
          encodeOutput: (_) => throw StateError('bad output'),
          handler: (_, input) async => input,
        );

        await expectLater(
          () => procedure.invoke(context, {'id': '1'}),
          throwsA(
            isA<RpcException>()
                .having(
                  (error) => error.code,
                  'code',
                  RpcErrorCode.internalError,
                )
                .having(
                  (error) => error.message,
                  'message',
                  'Failed to encode RPC response for "user.encode".',
                ),
          ),
        );
      },
    );
  });
}

final class _NestedJsonValue {
  const _NestedJsonValue({required this.id});

  final String id;

  JsonObject toJson() => {'id': id};
}

final class _RecordingGuard implements RpcGuard {
  const _RecordingGuard(this.calls, this.name);

  final List<String> calls;
  final String name;

  @override
  void canActivate(RpcGuardContext context) {
    final permissions =
        context.procedure.firstMetadataValue('permissions')?['allOf'] as List?;
    calls.add(
      '$name:${context.procedure.rpcMethod}:${context.rpcContext.headers['x-trace-id']}:${context.procedure.guardTypes.single}:${permissions?.single}',
    );
  }
}
