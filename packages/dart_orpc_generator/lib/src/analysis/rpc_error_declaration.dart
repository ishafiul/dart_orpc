import 'package:analyzer/dart/element/element.dart';
import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:source_gen/source_gen.dart';

const _rpcErrorChecker = TypeChecker.typeNamed(
  RpcError,
  inPackage: 'dart_orpc_annotations',
);

/// The members of `RpcException` a generated details getter must not hide.
const _rpcExceptionMembers = {
  'code',
  'message',
  'details',
  'diagnostic',
  'statusCode',
  'validationIssues',
  'toResponse',
  'toString',
  'hashCode',
  'runtimeType',
  'noSuchMethod',
};

/// A class annotated with `@RpcError`: the typed details of an application
/// error code.
final class RpcErrorDeclaration {
  const RpcErrorDeclaration({
    required this.element,
    required this.code,
    required this.message,
  });

  final ClassElement element;
  final RpcErrorCode code;
  final String message;

  String get className => element.displayName;

  /// The generated mixin that implements `RpcErrorDetails`.
  String get mixinName => '_\$${className}RpcError';

  /// The generated extension on `RpcException` that decodes the details.
  String get extensionName => '${className}RpcError';

  /// The extension's getter, such as `outOfStock` for `OutOfStock`.
  String get getterName =>
      '${className.substring(0, 1).toLowerCase()}${className.substring(1)}';
}

/// [element]'s `@RpcError` declaration, or `null` when it has none.
///
/// Fails the build when the annotated element is not a public, non-generic
/// class, the code is not upper snake case or is a built-in code's, the
/// status is not 4xx or 5xx, or the message is empty.
///
/// Whether the class is a DTO that mixes in the generated mixin is checked
/// where a procedure declares it: the mixin and `toJson` may come from code
/// generated in the same build step.
RpcErrorDeclaration? readRpcErrorDeclaration(Element element) {
  final annotation = _rpcErrorChecker.firstAnnotationOfExact(element);
  if (annotation == null) return null;
  final reader = ConstantReader(annotation);
  final wireName = reader.read('code').stringValue;
  final status = reader.read('status').intValue;
  final message = reader.read('message').stringValue;

  Never fail(String reason) => throw InvalidGenerationSourceError(
    '@RpcError on "${element.displayName}" $reason',
    element: element,
  );

  if (element is! ClassElement) fail('must annotate a class.');
  if (element.isPrivate) fail('must annotate a public class.');
  if (element.typeParameters.isNotEmpty) {
    fail('must annotate a class without type parameters.');
  }
  final code = RpcErrorCode(wireName, status);
  if (code.isBuiltIn) {
    fail(
      'uses the built-in code "$wireName". Choose an application code, or '
      'throw RpcException(code: RpcErrorCode.${_builtInName(code)}, ...) '
      'with untyped details.',
    );
  }
  if (status < 400 || status > 599) {
    fail('has status $status; an error status is from 400 to 599.');
  }
  if (!code.isValidCustom) {
    fail(
      'has code "$wireName"; codes are upper snake case, such as '
      '"OUT_OF_STOCK".',
    );
  }
  if (message.trim().isEmpty) fail('needs a non-empty message.');
  final declaration = RpcErrorDeclaration(
    element: element,
    code: code,
    message: message,
  );
  if (_rpcExceptionMembers.contains(declaration.getterName)) {
    fail(
      'would generate the getter "${declaration.getterName}", which '
      'RpcException already has. Rename the class.',
    );
  }
  return declaration;
}

String _builtInName(RpcErrorCode code) {
  final parts = code.wireName.toLowerCase().split('_');
  return [
    parts.first,
    for (final part in parts.skip(1))
      '${part.substring(0, 1).toUpperCase()}${part.substring(1)}',
  ].join();
}
