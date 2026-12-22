import 'dto_schema_metadata.dart';
import 'rpc_context.dart';
import 'rpc_input_stream_procedure.dart';
import 'rpc_exception.dart';
import 'procedure_metadata.dart';
import 'rpc_procedure.dart';
import 'rpc_request.dart';

/// How a dispatch fills the fields that a request header is bound to.
enum HeaderBindingMode {
  /// A present header overrides the input, even a field the input already
  /// carries. Use this for a call received from a transport: the header is
  /// the client's (or a trusted proxy's), and it is the source of truth for
  /// a header-bound field.
  overrideInput,

  /// A header fills only a field the input leaves out; a field the caller
  /// set explicitly is kept. Use this for an in-process `context.invoke`
  /// call, where the headers belong to the original client but the input was
  /// chosen by the calling procedure, so the client must not silently
  /// redirect it.
  fillAbsent,
}

final class RpcProcedureRegistry {
  RpcProcedureRegistry(Iterable<RegisteredRpcProcedure> procedures)
    : _procedures = _indexProcedures(procedures);

  final Map<String, _CompiledProcedure> _procedures;

  Iterable<String> get methods => _procedures.keys;
  Iterable<RegisteredRpcProcedure> get procedures =>
      _procedures.values.map((entry) => entry.procedure);

  /// The metadata of the procedure registered as [method], if there is one.
  ProcedureMetadata? metadataOf(String method) =>
      _procedures[method]?.procedure.metadata;

  /// The kind of the procedure registered as [method], if there is one.
  RpcProcedureKind? kindOf(String method) =>
      _procedures[method]?.procedure.kind;

  Future<Object?> dispatchUnary(
    RpcContext context,
    RpcRequest request, {
    HeaderBindingMode headers = HeaderBindingMode.overrideInput,
  }) async {
    final compiled = _procedures[request.method];
    if (compiled == null) {
      throw _notFound(request.method);
    }
    final procedure = compiled.procedure;
    if (procedure is! RpcCallableProcedure) {
      throw _wrongKind(request.method, procedure.kind, 'unary');
    }

    return procedure.invoke(
      context,
      _bindHeaders(context, compiled.headerBindings, request.input, headers),
    );
  }

  Stream<Object?> dispatchStream(
    RpcContext context,
    RpcRequest request, {
    HeaderBindingMode headers = HeaderBindingMode.overrideInput,
  }) async* {
    final compiled = _procedures[request.method];
    if (compiled == null) {
      throw _notFound(request.method);
    }
    final procedure = compiled.procedure;
    if (procedure is! RpcCallableStreamProcedure) {
      throw _wrongKind(request.method, procedure.kind, 'server stream');
    }

    yield* procedure.invokeStream(
      context,
      _bindHeaders(context, compiled.headerBindings, request.input, headers),
    );
  }

  /// Calls the client-stream or bidirectional procedure [method] with
  /// [inputs], the raw JSON inputs the client sends, and returns its encoded
  /// outputs: one event for a client stream.
  ///
  /// Header-bound fields do not apply: each input is a whole message.
  Stream<Object?> dispatchInputStream(
    RpcContext context,
    String method,
    Stream<Object?> inputs,
  ) {
    final compiled = _procedures[method];
    if (compiled == null) return Stream.error(_notFound(method));
    final procedure = compiled.procedure;
    if (procedure is! RpcCallableInputStreamProcedure) {
      return Stream.error(
        _wrongKind(method, procedure.kind, 'client or bidirectional stream'),
      );
    }
    return procedure.invokeInputStream(context, inputs);
  }

  static RpcException _wrongKind(
    String method,
    RpcProcedureKind kind,
    String called,
  ) => RpcException.badRequest(
    'RPC procedure "$method" is ${switch (kind) {
      RpcProcedureKind.unary => 'unary',
      RpcProcedureKind.serverStream => 'a server stream',
      RpcProcedureKind.clientStream => 'a client stream',
      RpcProcedureKind.bidiStream => 'a bidirectional stream',
    }}, not a $called call.',
  );

  Future<Object?> dispatch(RpcContext context, RpcRequest request) {
    return dispatchUnary(context, request);
  }

  static RpcException _notFound(String method) {
    return RpcException.notFound('No RPC procedure registered for "$method".');
  }

  static Object? _bindHeaders(
    RpcContext context,
    List<_HeaderBinding> headerBindings,
    Object? input,
    HeaderBindingMode mode,
  ) {
    if (headerBindings.isEmpty || input is! Map) return input;
    context.prepareHeaderLookup(headerBindings.length);
    final boundInput = <Object?, Object?>{...input};
    for (final binding in headerBindings) {
      if (mode == HeaderBindingMode.fillAbsent &&
          boundInput.containsKey(binding.parameterName)) {
        continue;
      }
      final value = context.headerValue(binding.wireName);
      if (value != null) {
        boundInput[binding.parameterName] = binding.decode(value);
      }
    }
    return boundInput;
  }

  static Map<String, _CompiledProcedure> _indexProcedures(
    Iterable<RegisteredRpcProcedure> procedures,
  ) {
    final indexed = <String, _CompiledProcedure>{};

    for (final procedure in procedures) {
      if (indexed.containsKey(procedure.method)) {
        throw StateError('Duplicate RPC procedure "${procedure.method}".');
      }

      indexed[procedure.method] = _CompiledProcedure(procedure);
    }

    return Map.unmodifiable(indexed);
  }
}

final class _CompiledProcedure {
  _CompiledProcedure(this.procedure)
    : headerBindings = [
        for (final parameter in procedure.metadata.parameters)
          if (parameter.source == ProcedureParameterSourceKind.header)
            _HeaderBinding(parameter),
      ];
  final RegisteredRpcProcedure procedure;
  final List<_HeaderBinding> headerBindings;
}

/// An input field that a request header fills.
final class _HeaderBinding {
  _HeaderBinding(ProcedureParameterMetadata parameter)
    : parameterName = parameter.parameterName,
      wireName = parameter.wireName.toLowerCase(),
      _valueType = parameter.valueType ?? _typeOf(parameter.typeCode);

  final String parameterName;
  final String wireName;
  final DtoFieldType? _valueType;

  static final _decimalInt = RegExp(r'^-?[0-9]+$');
  static final _jsonNumber = RegExp(
    r'^-?(?:0|[1-9][0-9]*)(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?$',
  );

  static DtoFieldType? _typeOf(String typeCode) =>
      switch (typeCode.trim().replaceFirst(RegExp(r'\?$'), '')) {
        'int' => const DtoIntegerType(),
        'double' || 'num' => const DtoNumberType(),
        'bool' => const DtoBooleanType(),
        _ => null,
      };

  /// The JSON value [text] stands for, spelled as REST headers are.
  ///
  /// Text that is not a valid value stays as it is, for the DTO to reject.
  Object decode(String text) {
    final decoded = switch (_valueType) {
      DtoIntegerType() when _decimalInt.hasMatch(text) => int.tryParse(text),
      DtoNumberType() when _jsonNumber.hasMatch(text) => _finite(text),
      DtoBooleanType() => switch (text.toLowerCase()) {
        'true' || '1' => true,
        'false' || '0' => false,
        _ => null,
      },
      DtoEnumType(:final values) =>
        values.where((value) => '$value' == text).firstOrNull,
      _ => null,
    };
    return decoded ?? text;
  }

  static double? _finite(String text) {
    final value = double.parse(text);
    return value.isFinite ? value : null;
  }
}
