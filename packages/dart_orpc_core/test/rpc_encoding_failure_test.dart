import 'dart:convert';

import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:test/test.dart';

ProcedureMetadata _metadata(RpcProcedureKind kind) => ProcedureMetadata(
  rpcMethod: 'item.get',
  controllerNamespace: 'item',
  methodName: 'get',
  outputTypeCode: 'int',
  kind: kind,
);

Object? _brokenToJson(int output) => throw StateError('no JSON for $output');

void main() {
  final context = RpcContext(headers: const {});

  Future<void> run(RegisteredRpcProcedure procedure) => switch (procedure) {
    RpcCallableProcedure() => procedure.invoke(context, null),
    RpcCallableStreamProcedure() =>
      procedure.invokeStream(context, null).drain<void>(),
    RpcCallableInputStreamProcedure() =>
      procedure.invokeInputStream(context, const Stream.empty()).drain<void>(),
    _ => fail('Unexpected procedure $procedure'),
  };

  final procedures = <RegisteredRpcProcedure>[
    RpcUnaryProcedure<Object?, int>(
      method: 'item.get',
      metadata: _metadata(RpcProcedureKind.unary),
      decodeInput: (raw) => raw,
      encodeOutput: _brokenToJson,
      handler: (_, _) => 1,
    ),
    RpcStreamProcedure<Object?, int>(
      method: 'item.get',
      metadata: _metadata(RpcProcedureKind.serverStream),
      decodeInput: (raw) => raw,
      encodeOutput: _brokenToJson,
      handler: (_, _) => Stream.value(1),
    ),
    RpcClientStreamProcedure<Object?, int>(
      method: 'item.get',
      metadata: _metadata(RpcProcedureKind.clientStream),
      decodeInput: (raw) => raw,
      encodeOutput: _brokenToJson,
      handler: (_, _) => 1,
    ),
    RpcBidiStreamProcedure<Object?, int>(
      method: 'item.get',
      metadata: _metadata(RpcProcedureKind.bidiStream),
      decodeInput: (raw) => raw,
      encodeOutput: _brokenToJson,
      handler: (_, _) => Stream.value(1),
    ),
  ];

  for (final procedure in procedures) {
    group('Given a ${procedure.kind.name} procedure whose output does not '
        'encode', () {
      test('When it is called Then the error keeps the cause and its stack '
          'trace', () async {
        try {
          await run(procedure);
          fail('The call should fail.');
        } on RpcException catch (error, stackTrace) {
          expect(error.code, RpcErrorCode.internalError);
          expect(
            error.diagnostic,
            isStateError.having(
              (cause) => cause.message,
              'message',
              'no JSON for 1',
            ),
          );
          expect('$stackTrace', contains('_brokenToJson'));
          expect(
            jsonEncode(error.toResponse().toJson()),
            isNot(contains('no JSON for')),
          );
        }
      });
    });
  }
}
