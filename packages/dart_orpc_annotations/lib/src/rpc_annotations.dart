final class Module {
  const Module({
    this.imports = const [],
    this.controllers = const [],
    this.providers = const [],
    this.bindings = const [],
    this.exports = const [],
    this.global = false,
  });

  final List<Type> imports;
  final List<Type> controllers;
  final List<Type> providers;
  final List<RpcProviderBinding> bindings;
  final List<Type> exports;

  /// Whether this module's explicitly exported providers are visible to every
  /// module in the reachable application graph.
  final bool global;
}

/// Binds an injectable token to a generated class or factory.
///
/// Providers are singletons within one generated application container. A
/// provider that implements `RpcInitializable` is initialized right after it
/// is built and before anything that depends on it; one that implements
/// `RpcDisposable` is disposed when the app closes.
final class RpcProviderBinding {
  const RpcProviderBinding.useClass({
    required this.provide,
    required this.useClass,
  }) : factory = null;

  const RpcProviderBinding.useFactory({
    required this.provide,
    required this.factory,
  }) : useClass = null;

  /// Type consumed by constructor parameters and exported by the module.
  final Type provide;

  /// Injectable class used to create [provide].
  final Type? useClass;

  /// Top-level function, static method or constructor that creates
  /// [provide]. It may return a `Future`: the app awaits it while it is
  /// built, before building anything that depends on it.
  final Function? factory;
}

final class Controller {
  const Controller(this.namespace);

  final String namespace;
}

/// Marks a provider that holds business logic.
///
/// List it in the `providers` of the module that owns its folder. Controllers
/// may depend on services; services may depend on other services and on
/// repositories. Never construct it by hand: the module provides one instance.
final class Service {
  const Service();
}

/// Marks a provider that reads and writes persistent data.
///
/// List it in the `providers` of the module that owns its folder. Services
/// depend on repositories; controllers and other repositories do not. A
/// repository reaches infrastructure, such as a database client, through
/// `RpcProviderBinding` factories.
final class Repository {
  const Repository();
}

final class RestMapping {
  const RestMapping.get(String path, {this.statusCode, this.headers = const {}})
    : method = 'GET',
      rawPath = path,
      isSse = false;

  const RestMapping.post(
    String path, {
    this.statusCode,
    this.headers = const {},
  }) : method = 'POST',
       rawPath = path,
       isSse = false;

  const RestMapping.put(String path, {this.statusCode, this.headers = const {}})
    : method = 'PUT',
      rawPath = path,
      isSse = false;

  const RestMapping.patch(
    String path, {
    this.statusCode,
    this.headers = const {},
  }) : method = 'PATCH',
       rawPath = path,
       isSse = false;

  const RestMapping.delete(
    String path, {
    this.statusCode,
    this.headers = const {},
  }) : method = 'DELETE',
       rawPath = path,
       isSse = false;

  /// A `GET` route that streams the procedure's events as server-sent
  /// events. Input comes from the path, query and headers.
  const RestMapping.sse(String path, {this.statusCode, this.headers = const {}})
    : method = 'GET',
      rawPath = path,
      isSse = true;

  /// A `POST` route that streams the procedure's events as server-sent
  /// events, with input in the JSON body, like a `POST` route.
  ///
  /// Use it for streams that act (a chat message, a generation) or whose
  /// input doesn't belong in a URL, where proxies and access logs keep it.
  /// Browsers' `EventSource` only sends `GET`; read these with `fetch`.
  const RestMapping.ssePost(
    String path, {
    this.statusCode,
    this.headers = const {},
  }) : method = 'POST',
       rawPath = path,
       isSse = true;

  final int? statusCode;
  final Map<String, String> headers;
  final String method;
  final String rawPath;
  final bool isSse;

  String get path {
    if (rawPath.isEmpty) {
      return '/';
    }

    return rawPath.startsWith('/') ? rawPath : '/$rawPath';
  }
}

final class RpcMethod {
  const RpcMethod({
    this.name,
    this.path,
    this.summary,
    this.description,
    this.tags = const [],
    this.errors = const [],
    this.examples = const [],
  });

  final String? name;
  final RestMapping? path;

  /// A one-line title for the procedure, such as `Create a todo`, which API
  /// references list in place of the procedure name.
  final String? summary;

  /// What the procedure does, in as much detail as needed.
  final String? description;
  final List<String> tags;

  /// The errors the procedure can answer with, beyond those the framework
  /// raises itself, such as `BAD_REQUEST` for invalid input.
  ///
  /// Each entry is an `RpcErrorCode` constant, such as `RpcErrorCode.notFound`
  /// or an application code, or a class annotated with [RpcError]. OpenAPI
  /// documents them with the procedure, and the generator checks that no two
  /// declared codes share a wire name.
  final List<Object> errors;

  /// Example calls, which OpenAPI shows with the operation.
  final List<RpcExample> examples;
}

/// An example call of a procedure, for `RpcMethod.examples`.
///
/// ```dart
/// @RpcMethod(
///   path: RestMapping.put('/todos/:id'),
///   examples: [
///     RpcExample(
///       'rename',
///       summary: 'Rename a todo',
///       input: {'id': 1, 'title': 'Buy milk'},
///       output: {'id': 1, 'title': 'Buy milk', 'done': false},
///     ),
///   ],
/// )
/// ```
final class RpcExample {
  const RpcExample(this.name, {this.summary, this.input, this.output});

  /// Names the example in OpenAPI; unique among the method's examples.
  final String name;
  final String? summary;

  /// The input as constant JSON, keyed by wire name. Give the whole input:
  /// with a REST mapping, the fields bound to the path, query and headers
  /// become those parameters' examples and the rest is the body's. A method
  /// that takes parameters rather than an input DTO is keyed by their names.
  final Object? input;

  /// The output as constant JSON, or one event of a stream.
  final Object? output;
}

/// Declares a DTO as the typed details of an application error code.
///
/// ```dart
/// @RpcError('OUT_OF_STOCK', status: 409, message: 'The item is out of stock.')
/// @JsonSerializable()
/// class OutOfStock with _$OutOfStockRpcError {
///   const OutOfStock({required this.sku, required this.available});
///   ...
/// }
/// ```
///
/// The generated `_$OutOfStockRpcError` mixin implements `RpcErrorDetails`,
/// so a procedure throws `RpcException.withDetails(OutOfStock(...))`, and the
/// generated `exception.outOfStock` getter decodes the details on a client.
/// List the class in `RpcMethod.errors` to document it with a procedure.
final class RpcError {
  const RpcError(this.code, {required this.status, required this.message});

  /// The wire name, in upper snake case, such as `OUT_OF_STOCK`. It must not
  /// be a built-in code's.
  final String code;

  /// The HTTP status, from 400 to 599.
  final int status;

  /// The message `RpcException.withDetails` uses when it is given none.
  final String message;
}

final class UseGuards {
  const UseGuards(this.guards);

  final List<Type> guards;
}

/// Runs a controller's procedures, or one method, inside `ProcedureInterceptor`s.
///
/// The first is outermost, and a controller's are outside its methods'. Each
/// type must be a provider the module can inject, as a guard must.
final class UseInterceptors {
  const UseInterceptors(this.interceptors);

  final List<Type> interceptors;
}

/// Declares that a procedure takes an HTTP Bearer token.
///
/// This annotation describes the public API contract. Applications still
/// provide the guard that validates the token and populates [RpcContext].
final class BearerAuth {
  const BearerAuth({required this.guard, this.required = true});

  /// Application guard that validates the bearer token.
  final Type guard;

  /// Whether calls need the token. `false` documents that anonymous calls
  /// work too; the guard must let them through, as a `JwtAuthGuard` whose
  /// `requiresCredential` is `false` does.
  final bool required;
}

/// Declares that a procedure takes an API key in a request header.
///
/// Like [BearerAuth], this documents the contract: OpenAPI gets an `apiKey`
/// security scheme named [scheme] for [header]. The application's [guard],
/// typically an `ApiKeyAuthGuard`, checks the key and must also be listed
/// in `@UseGuards`.
final class ApiKeyAuth {
  const ApiKeyAuth({
    required this.guard,
    this.header = 'x-api-key',
    this.scheme = 'apiKeyAuth',
    this.required = true,
  });

  /// Application guard that validates the key.
  final Type guard;

  /// The request header that carries the key.
  final String header;

  /// The OpenAPI security scheme name. Procedures that read the key from
  /// different headers need different names.
  final String scheme;

  /// Whether calls need the key; see [BearerAuth.required].
  final bool required;
}

/// Marks a streaming procedure as resumable from a cursor in its events.
///
/// [cursor] names the event DTO field, a non-null `String` or `int`, that
/// identifies each event's position. The server then tags every event with
/// that cursor: an `id:` line on Server-Sent Events and a `cursor` on
/// WebSocket `next` frames. A client that reconnects sends the last cursor it
/// saw (`Last-Event-ID`, or `resumeAfter` on the WebSocket call frame), and
/// the procedure reads it from `context.resumeCursor` to continue after it.
final class ResumableStream {
  const ResumableStream({required this.cursor});

  /// The Dart name of the event field that holds the cursor.
  final String cursor;
}

/// Limits an `RpcFile` input field: its size in bytes and the media types it
/// may declare. `image/*` accepts any image type.
///
/// Validation checks the declared `Content-Type`, which the client chooses;
/// inspect the bytes when the real format matters.
final class FileLimits {
  const FileLimits({this.maxBytes, this.contentTypes = const []});

  final int? maxBytes;
  final List<String> contentTypes;
}

final class RpcMetadata {
  const RpcMetadata(this.key);

  final String key;
}

final class RpcInputField<T> {
  const RpcInputField(this.field, [this.name]);

  final String field;
  final String? name;
}

final class RpcInputBinding<T> {
  const RpcInputBinding({
    this.path = const [],
    this.query = const [],
    this.headers = const [],
    this.body = const [],
  });

  final List<RpcInputField<T>> path;
  final List<RpcInputField<T>> query;
  final List<RpcInputField<T>> headers;
  final List<RpcInputField<T>> body;
}

final class RpcInput {
  const RpcInput({this.binding});

  final RpcInputBinding<dynamic>? binding;
}

final class PathParam {
  const PathParam([this.name]);

  final String? name;
}

final class QueryParam {
  const QueryParam([this.name]);

  final String? name;
}

final class Body {
  const Body();
}

final class FromPath {
  const FromPath([this.name]);

  final String? name;
}

final class FromQuery {
  const FromQuery([this.name]);

  final String? name;
}

final class FromHeader {
  const FromHeader([this.name]);

  final String? name;
}
