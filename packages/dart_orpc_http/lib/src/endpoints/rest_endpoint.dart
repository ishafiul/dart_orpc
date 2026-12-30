import 'dart:async';
import 'dart:io';

import 'package:dart_orpc_core/dart_orpc_core.dart';

import '../media_type.dart';
import '../message/json_response.dart';
import '../message/rpc_http_request.dart';
import '../message/rpc_http_response.dart';
import '../message/rpc_http_response_control.dart';
import '../routing/rest_route.dart';
import '../routing/rest_route_registry.dart';
import '../rpc_observer.dart';
import 'call_pipeline.dart';
import 'multipart_inputs.dart';

/// Answers requests to the generated REST routes and hand-written
/// [RpcHttpRoute]s of a [RestRouteRegistry].
final class RestEndpoint {
  const RestEndpoint(this._routes, this._pipeline);

  final RestRouteRegistry _routes;
  final CallPipeline _pipeline;

  /// Answers [request], whose normalized path is [path], or returns null
  /// when no route has its path.
  FutureOr<RpcHttpResponse>? handle(
    RpcHttpRequest request, {
    required String path,
  }) {
    final resolution = resolveRestRequest(_routes, request);
    final match = resolution.match;
    if (match != null) {
      return resolution.isMalformed
          ? requestErrorResponse(
              RpcException.badRequest(
                'Request path has a percent escape that is not valid UTF-8.',
              ),
              request,
            )
          : _call(match, request, path);
    }
    final methods = resolution.allowedMethods;
    return methods.isEmpty ? null : _otherMethod(request, methods);
  }

  /// Answers a known path asked with a method none of its routes takes.
  RpcHttpResponse _otherMethod(RpcHttpRequest request, List<String> methods) {
    final allow = _allowHeader(methods);
    return request.method.toUpperCase() == 'OPTIONS'
        ? RpcHttpResponse(
            statusCode: HttpStatus.noContent,
            headers: {'allow': allow},
          )
        : methodNotAllowedResponse(
            'REST endpoint only accepts $allow requests.',
            allow: allow,
          );
  }

  /// Answers a matched route. Without a context factory, guards or an async
  /// controller method, the answer needs no Future.
  FutureOr<RpcHttpResponse> _call(
    RestRouteMatch match,
    RpcHttpRequest request,
    String path,
  ) {
    try {
      if (_contentTypeError(match.route, request, _pipeline.multipartInputs)
          case final error?) {
        throw error;
      }
      final context = _pipeline.contextFor(request, path: path);
      final response = context is Future<RpcContext>
          ? context.then((context) => _guarded(match, context, request))
          : _guarded(match, context, request);
      return response is Future<RpcHttpResponse>
          ? _catchFailure(response, request)
          : response;
    } catch (error, stack) {
      return _pipeline.failure(error, stack, request);
    }
  }

  /// [response], with a failure answered like a synchronous one.
  Future<RpcHttpResponse> _catchFailure(
    Future<RpcHttpResponse> response,
    RpcHttpRequest request,
  ) async {
    try {
      return await response;
    } catch (error, stack) {
      return _pipeline.failure(error, stack, request);
    }
  }

  /// Runs the route's guards, then its handler with what they bound. The
  /// input is decoded first, as over RPC, so guards can check it.
  FutureOr<RpcHttpResponse> _guarded(
    RestRouteMatch match,
    RpcContext context,
    RpcHttpRequest request,
  ) {
    final route = match.route;
    final metadata = route.metadata;
    if (metadata != null) {
      currentRpcCallObservation()?.identify(metadata.rpcMethod);
      if (route.guards.isNotEmpty) {
        final decodeInput = route.decodeInput;
        final input = decodeInput?.call(request, match.pathParameters);
        return runRpcGuards(
          route.guards,
          rpcContext: context,
          procedure: metadata,
          input: input,
          inputUnavailable: decodeInput == null
              ? _inputUnavailable(metadata)
              : null,
        ).then(
          (context) => _respond(
            match,
            context,
            request,
            decoded: decodeInput == null ? null : (input,),
          ),
        );
      }
    }
    return _respond(match, context, request);
  }

  /// Runs the route's handler, then applies the [RpcHttpResponseControl]
  /// the procedure may have changed. [decoded] holds the input when the
  /// guards already needed it.
  FutureOr<RpcHttpResponse> _respond(
    RestRouteMatch match,
    RpcContext context,
    RpcHttpRequest request, {
    (Object?,)? decoded,
  }) {
    final response = _runHandler(match, context, request, decoded);
    RpcHttpResponse controlled(RpcHttpResponse response) =>
        context.binding(rpcHttpResponseKey)?.apply(response) ?? response;
    return response is Future<RpcHttpResponse>
        ? response.then(controlled)
        : controlled(response);
  }

  FutureOr<RpcHttpResponse> _runHandler(
    RestRouteMatch match,
    RpcContext context,
    RpcHttpRequest request,
    (Object?,)? decoded,
  ) {
    final pathParameters = match.pathParameters;
    switch (match.route) {
      case final RestUnaryRoute route:
        final inputHandler = route.inputHandler;
        final output = decoded != null && inputHandler != null
            ? inputHandler(context, request, pathParameters, decoded.$1)
            : route.handler(context, request, pathParameters);
        return output is Future<Object?>
            ? output.then((output) => _unaryResponse(route, output))
            : _unaryResponse(route, output);
      case RpcHttpRoute(:final handler):
        return handler(context, request, pathParameters);
      case RestStreamRoute(
        :final handler,
        :final inputHandler,
        :final metadata,
      ):
        return _pipeline.eventStream(
          decoded != null && inputHandler != null
              ? inputHandler(context, request, pathParameters, decoded.$1)
              : handler(context, request, pathParameters),
          request: request,
          context: context,
          statusCode: metadata?.path?.statusCode ?? HttpStatus.ok,
          headers: metadata?.path?.headers ?? const {},
          cursorKey: metadata?.resumeCursorKey,
        );
    }
  }

  RpcHttpResponse _unaryResponse(RestUnaryRoute route, Object? output) {
    if (output is RpcHttpResponse) return output;
    final status = route.metadata?.path?.statusCode;
    final headers = route.metadata?.path?.headers ?? const <String, String>{};
    if (route.metadata?.outputTypeCode == 'void') {
      return RpcHttpResponse(
        statusCode: status ?? HttpStatus.noContent,
        headers: headers,
      );
    }
    if (status == HttpStatus.noContent || status == HttpStatus.notModified) {
      return RpcHttpResponse(statusCode: status!, headers: headers);
    }
    return RpcHttpResponse(
      statusCode: status ?? HttpStatus.ok,
      headers: headers.isEmpty
          ? _jsonContentType
          : {..._jsonContentType, ...headers},
      body: output is RpcJsonBytes
          ? output.toJsonBytes()
          : _pipeline.encodeJson(output),
    );
  }
}

/// Why the guards of a route without an input decoder cannot see the input
/// of the procedure [metadata] describes, or null when it takes none.
String? _inputUnavailable(ProcedureMetadata metadata) =>
    metadata.inputTypeCode == null && metadata.parameters.isEmpty
    ? null
    : 'A guard of "${metadata.rpcMethod}" read the input of a REST call, '
          'which is not available. Take the input as one @RpcInput DTO, and '
          'run build_runner again if the code was generated by an older '
          'dart_orpc_generator.';

const _jsonContentType = {'content-type': 'application/json; charset=utf-8'};

/// The `Allow` header of a REST path whose routes take [routeMethods]: those
/// methods, `HEAD` when `GET` is among them, and `OPTIONS`, which every REST
/// path answers (RFC 9110, section 9.3.7), sorted.
String _allowHeader(List<String> routeMethods) {
  final methods = {...routeMethods, 'OPTIONS'};
  if (methods.contains('GET')) methods.add('HEAD');
  return (methods.toList()..sort()).join(', ');
}

/// Why [route] refuses [request]'s `Content-Type`, or null when it takes
/// it, checked before guards and decoding.
///
/// A REST body route (its procedure metadata has a `body` parameter) takes
/// a JSON media type, and `multipart/form-data` only for an `@RpcInput`
/// body that [multipartInputs] accepts. A body with no `Content-Type` is
/// refused; a request with neither passes, so an optional body can be left
/// out. Routes without a body, and hand-written routes without metadata,
/// are not checked.
RpcException? _contentTypeError(
  RegisteredRestRoute route,
  RpcHttpRequest request,
  MultipartInputs multipartInputs,
) {
  final header = lookupRestHeader(request.headers, 'content-type');
  if (header == null && !hasRequestBody(request)) return null;
  if (isJsonMediaType(header)) return null;
  final metadata = route.metadata;
  if (metadata == null ||
      !metadata.parameters.any(
        (parameter) => parameter.source == ProcedureParameterSourceKind.body,
      )) {
    return null;
  }
  final multipartAllowed = multipartInputs.accepts(metadata);
  if (multipartAllowed && isMultipartMediaType(header)) return null;
  return RpcException(
    code: RpcErrorCode.unsupportedMediaType,
    message: multipartAllowed
        ? 'REST request bodies require an application/json or '
              'multipart/form-data content type.'
        : 'REST request bodies require an application/json content type.',
  );
}
