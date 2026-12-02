import 'dart:convert';

import 'package:benchmark_workloads/benchmark_workloads.dart';
import 'package:serverpod/serverpod.dart';

const _message = 'Hello, World!';

final class PlaintextRoute extends Route {
  PlaintextRoute();

  @override
  Result handleCall(Session session, Request request) {
    return Response.ok(
      body: Body.fromString(_message, mimeType: MimeType.plainText),
    );
  }
}

/// What a page handler reads on a browser request: the user agent, the
/// languages and the session cookie, answered as their sizes.
final class HeadersRoute extends Route {
  HeadersRoute();

  @override
  Result handleCall(Session session, Request request) {
    final agent = request.headers.userAgent ?? '';
    final languages = request.headers.acceptLanguage?.values.length ?? 0;
    final cookie = request.headers.cookie?.cookies
        .where((c) => c.name == 'session')
        .firstOrNull
        ?.value;
    return Response.ok(
      body: Body.fromString(
        '${agent.length} $languages ${cookie?.length ?? 0}',
        mimeType: MimeType.plainText,
      ),
    );
  }
}

final class JsonRoute extends Route {
  JsonRoute();

  @override
  Result handleCall(Session session, Request request) {
    return Response.ok(
      body: Body.fromString(
        jsonEncode(const {'message': _message}),
        mimeType: MimeType.json,
      ),
    );
  }
}

final class EchoRoute extends Route {
  EchoRoute() : super(methods: const {Method.post});

  @override
  Future<Result> handleCall(Session session, Request request) async {
    final input = jsonDecode(await request.readAsString());
    return Response.ok(
      body: Body.fromString(jsonEncode(input), mimeType: MimeType.json),
    );
  }
}

final class CatalogRoute extends Route {
  CatalogRoute() : super(methods: const {Method.get});

  @override
  Result handleCall(Session session, Request request) {
    try {
      final query = request.url.queryParameters;
      return _jsonResponse(
        buildCatalog(
          category: query['category'] ?? '',
          page: int.parse(query['page'] ?? ''),
          limit: int.parse(query['limit'] ?? ''),
        ),
      );
    } on FormatException catch (error) {
      return _badRequest(error.message);
    }
  }
}

final class CheckoutRoute extends Route {
  CheckoutRoute() : super(methods: const {Method.post});

  @override
  Future<Result> handleCall(Session session, Request request) async {
    try {
      return _jsonResponse(
        processCheckout(jsonDecode(await request.readAsString())),
      );
    } on FormatException catch (error) {
      return _badRequest(error.message);
    }
  }
}

Response _jsonResponse(Object? body) {
  return Response.ok(
    body: Body.fromString(jsonEncode(body), mimeType: MimeType.json),
  );
}

Response _badRequest(String message) {
  return Response(
    400,
    body: Body.fromString(
      jsonEncode({'error': message}),
      mimeType: MimeType.json,
    ),
  );
}
