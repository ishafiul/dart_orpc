import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:test/test.dart';

String _cursorOf(int item) => 'after-$item';

void main() {
  group('Given rows fetched with one extra row', () {
    test('When there are more rows than the limit then a cursor follows', () {
      final page = CursorPage.fromOverfetch(
        [1, 2, 3],
        limit: 2,
        cursorOf: _cursorOf,
      );

      expect(page.items, [1, 2]);
      expect(page.nextCursor, 'after-2');
      expect(page.hasMore, isTrue);
    });

    test('When the rows fit the limit then it is the last page', () {
      final page = CursorPage.fromOverfetch(
        [1, 2],
        limit: 2,
        cursorOf: _cursorOf,
      );

      expect(page.items, [1, 2]);
      expect(page.nextCursor, isNull);
      expect(page.hasMore, isFalse);
    });

    test('When the limit is not positive then it fails', () {
      expect(
        () => CursorPage.fromOverfetch([1], limit: 0, cursorOf: _cursorOf),
        throwsArgumentError,
      );
    });

    test('When the rows change later then the page keeps its items', () {
      final rows = [1, 2, 3];
      final page = CursorPage.fromOverfetch(
        rows,
        limit: 5,
        cursorOf: _cursorOf,
      );

      rows.add(4);

      expect(page.items, [1, 2, 3]);
      expect(() => page.items.add(5), throwsUnsupportedError);
    });
  });

  group('Given a page of items', () {
    const page = CursorPage(items: [1, 2], nextCursor: 'c2');

    test('When encoded and decoded then it round-trips', () {
      final json = page.toJson((item) => '$item');

      expect(json, {
        'items': ['1', '2'],
        'nextCursor': 'c2',
      });
      final decoded = CursorPage<int>.fromJson(
        json,
        (item) => int.parse(item! as String),
      );
      expect(decoded.items, [1, 2]);
      expect(decoded.nextCursor, 'c2');
    });

    test('When mapped then items convert and the cursor is kept', () {
      final mapped = page.map((item) => item * 10);

      expect(mapped.items, [10, 20]);
      expect(mapped.nextCursor, 'c2');
    });

    test('When the last page is encoded then nextCursor is null', () {
      expect(const CursorPage(items: <int>[]).toJson((item) => item), {
        'items': <Object?>[],
        'nextCursor': null,
      });
    });
  });

  group('Given JSON that is not a page', () {
    test('When items is missing then decoding fails', () {
      expect(
        () => CursorPage<int>.fromJson(const {}, (item) => item! as int),
        throwsFormatException,
      );
    });

    test('When nextCursor is not a string then decoding fails', () {
      expect(
        () => CursorPage<int>.fromJson(const {
          'items': <Object?>[],
          'nextCursor': 3,
        }, (item) => item! as int),
        throwsFormatException,
      );
    });
  });
}
