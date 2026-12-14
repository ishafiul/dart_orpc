part of '../../rpc_module_generator.dart';

/// The errors [method] declares in `RpcMethod.errors`, in declaration order.
///
/// Each entry is an `RpcErrorCode` constant or an `@RpcError` class. Fails
/// the build for any other value, a code that is neither built in nor a
/// valid application code, a built-in name with another status, an
/// `@RpcError` class that is not a DTO mixing in its generated mixin, or a
/// wire name declared twice.
List<_ResolvedProcedureError> _resolveProcedureErrors(
  MethodElement method,
  ConstantReader annotationReader,
) {
  final errorsReader = annotationReader.peek('errors');
  if (errorsReader == null || errorsReader.isNull) return const [];
  final owner =
      '"${method.enclosingElement?.displayName ?? '<unknown>'}.${method.displayName}"';
  Never fail(String reason) => throw InvalidGenerationSourceError(
    'RPC method $owner $reason',
    element: method,
  );

  final errors = <_ResolvedProcedureError>[];
  final wireNames = <String>{};
  for (final entry in errorsReader.listValue) {
    final error = switch (entry.toTypeValue()) {
      final DartType type => _resolveDetailsError(type, fail),
      null => _resolveCodeError(entry, fail),
    };
    if (!wireNames.add(error.wireName)) {
      fail('declares the error code "${error.wireName}" more than once.');
    }
    errors.add(error);
  }
  return List.unmodifiable(errors);
}

_ResolvedProcedureError _resolveDetailsError(
  DartType type,
  Never Function(String reason) fail,
) {
  final element = type.element;
  final declaration = element == null ? null : readRpcErrorDeclaration(element);
  if (declaration == null) {
    fail(
      'declares "${type.getDisplayString()}" in errors, but it is not '
      'annotated with @RpcError.',
    );
  }
  final name = declaration.className;
  if (!_supportsGeneratedOutputCodec(type)) {
    fail(
      'declares "$name" in errors, but it is not a DTO: @RpcError classes '
      'need a fromJson constructor or static method and an instance toJson '
      'method.',
    );
  }
  if (!_rpcErrorDetailsChecker.isAssignableFromType(type)) {
    fail(
      'declares "$name" in errors, but it does not mix in the generated '
      '${declaration.mixinName}. Declare it as '
      '"class $name with ${declaration.mixinName}".',
    );
  }
  return _ResolvedProcedureError(
    wireName: declaration.code.wireName,
    statusCode: declaration.code.statusCode,
    detailsElement: declaration.element,
    message: declaration.message,
  );
}

_ResolvedProcedureError _resolveCodeError(
  DartObject entry,
  Never Function(String reason) fail,
) {
  final type = entry.type;
  if (type == null || !_rpcErrorCodeChecker.isExactlyType(type)) {
    fail(
      'declares a value of type "${type?.getDisplayString() ?? 'unknown'}" '
      'in errors. Entries are RpcErrorCode constants or '
      'classes annotated with @RpcError.',
    );
  }
  final reader = ConstantReader(entry);
  final code = RpcErrorCode(
    reader.read('wireName').stringValue,
    reader.read('statusCode').intValue,
  );
  final builtIn = RpcErrorCode.tryParseWireName(code.wireName);
  if (builtIn != null) {
    if (builtIn.statusCode != code.statusCode) {
      fail(
        'declares the built-in code "${code.wireName}" with status '
        '${code.statusCode}; it is always ${builtIn.statusCode}.',
      );
    }
    return _ResolvedProcedureError(
      wireName: code.wireName,
      statusCode: code.statusCode,
      builtInName: _rpcErrorCodeConstantName(code.wireName),
    );
  }
  if (!code.isValidCustom) {
    fail(
      'declares the error code ${code.wireName} with status '
      '${code.statusCode}. Application codes are upper snake case, such as '
      '"OUT_OF_STOCK", with a status from 400 to 599.',
    );
  }
  return _ResolvedProcedureError(
    wireName: code.wireName,
    statusCode: code.statusCode,
  );
}

/// The `RpcErrorCode` constant named for a built-in [wireName], such as
/// `notFound` for `NOT_FOUND`.
String _rpcErrorCodeConstantName(String wireName) {
  final parts = wireName.toLowerCase().split('_');
  return [
    parts.first,
    for (final part in parts.skip(1))
      '${part.substring(0, 1).toUpperCase()}${part.substring(1)}',
  ].join();
}

/// Fails the build when two procedures of [rootModule] declare the same
/// error code with a different status or details class: a client decodes
/// the code without knowing which procedure answered.
void _validateUniqueProcedureErrors(
  _ResolvedModule rootModule, {
  required InterfaceElement moduleElement,
}) {
  final declared = <String, (_ResolvedProcedureError, String)>{};
  for (final controller in rootModule.allControllers) {
    for (final procedure in controller.procedures) {
      final owner = '${controller.typeName}.${procedure.methodName}';
      for (final error in procedure.errors) {
        final existing = declared[error.wireName];
        if (existing == null) {
          declared[error.wireName] = (error, owner);
          continue;
        }
        final (first, firstOwner) = existing;
        if (first.statusCode != error.statusCode ||
            first.detailsElement != error.detailsElement) {
          throw InvalidGenerationSourceError(
            'Module "${moduleElement.displayName}" declares the error code '
            '"${error.wireName}" as ${first.describe} in $firstOwner and as '
            '${error.describe} in $owner. An error code means one thing '
            'across the API.',
            element: moduleElement,
          );
        }
      }
    }
  }
}
