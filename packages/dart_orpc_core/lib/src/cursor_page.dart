import 'json_utils.dart';

/// One page of a cursor-paginated list: the [items], and the cursor that
/// fetches the next page when there is one.
///
/// Return it from a procedure as `CursorPage<TodoDto>`: the generator
/// describes each instance as its own schema, such as `CursorPageTodoDto`,
/// validates it, and the generated client decodes it with the item type's
/// `fromJson`.
///
/// ```dart
/// @RpcMethod()
/// Future<CursorPage<TodoDto>> list(ListTodosDto input) async {
///   final rows = await _todos.after(input.cursor, limit: input.limit + 1);
///   return CursorPage.fromOverfetch(
///     rows.map(TodoDto.fromRow).toList(),
///     limit: input.limit,
///     cursorOf: (todo) => '${todo.id}',
///   );
/// }
/// ```
final class CursorPage<T> {
  const CursorPage({required this.items, this.nextCursor});

  /// The page for a query that fetched up to `limit + 1` rows: the first
  /// [limit] become [items], and when there were more, the cursor of the
  /// last item becomes [nextCursor].
  ///
  /// Fetching one extra row tells whether another page exists without a
  /// separate count query. Throws an [ArgumentError] when [limit] is not
  /// positive.
  factory CursorPage.fromOverfetch(
    List<T> rows, {
    required int limit,
    required String Function(T item) cursorOf,
  }) {
    if (limit < 1) {
      throw ArgumentError.value(limit, 'limit', 'must be positive');
    }
    if (rows.length <= limit) {
      return CursorPage(items: List.unmodifiable(rows));
    }
    final items = List<T>.unmodifiable(rows.take(limit));
    return CursorPage(items: items, nextCursor: cursorOf(items.last));
  }

  /// Decodes a page, with [fromJsonT] decoding each item.
  ///
  /// Throws a [FormatException] when [json] does not have the page's shape.
  factory CursorPage.fromJson(
    Map<String, Object?> json,
    T Function(Object? json) fromJsonT,
  ) {
    final items = json['items'];
    final nextCursor = json['nextCursor'];
    if (items is! List<Object?>) {
      throw const FormatException('A CursorPage needs an "items" list.');
    }
    if (nextCursor is! String?) {
      throw const FormatException(
        'A CursorPage "nextCursor" must be a string or null.',
      );
    }
    return CursorPage(
      items: List.unmodifiable(items.map(fromJsonT)),
      nextCursor: nextCursor,
    );
  }

  /// The items on this page, in order.
  final List<T> items;

  /// The cursor of the next page, or `null` on the last page.
  final String? nextCursor;

  /// Whether another page follows this one.
  bool get hasMore => nextCursor != null;

  /// This page with each item converted by [convert], keeping the cursor.
  CursorPage<R> map<R>(R Function(T item) convert) => CursorPage(
    items: List.unmodifiable(items.map(convert)),
    nextCursor: nextCursor,
  );

  /// Encodes the page, with [toJsonT] encoding each item.
  JsonObject toJson(Object? Function(T item) toJsonT) => {
    'items': [for (final item in items) toJsonT(item)],
    'nextCursor': nextCursor,
  };
}
