import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:test/test.dart';

void main() {
  final avatar = RpcFile(
    filename: 'a.png',
    bytes: [1, 2],
    contentType: 'image/png',
  );
  final note = RpcFile(filename: 'n.txt', bytes: [3]);

  group('Given an RpcFile', () {
    test('When it round-trips through JSON helpers Then it stays the same instance', () {
      expect(RpcFile.fromJson(avatar.toJson()), same(avatar));
    });

    test(
      'When fromJson gets anything else Then it throws a FormatException',
      () {
        expect(() => RpcFile.fromJson('a.png'), throwsFormatException);
        expect(() => RpcFile.fromJson(null), throwsFormatException);
      },
    );

    test('When the source list changes Then the file bytes do not', () {
      final source = [1, 2, 3];
      final file = RpcFile(filename: 'f', bytes: source);
      source[0] = 9;

      expect(file.bytes, [1, 2, 3]);
      expect(() => file.bytes[0] = 7, throwsUnsupportedError);
      expect(file.contentType, RpcFile.defaultContentType);
    });
  });

  group('Given a JSON tree with files', () {
    test('When files are extracted Then each is replaced by null and keyed by its JSON Pointer', () {
      final extracted = extractRpcFiles({
        'method': 'todo.attach',
        'input': {
          'id': 1,
          'avatar': avatar,
          'notes': [note, 'x'],
          'a/b~c': note,
        },
      });

      expect(extracted.json, {
        'method': 'todo.attach',
        'input': {
          'id': 1,
          'avatar': null,
          'notes': [null, 'x'],
          'a/b~c': null,
        },
      });
      expect(extracted.files, {
        '/input/avatar': avatar,
        '/input/notes/0': note,
        '/input/a~1b~0c': note,
      });
    });

    test(
      'When the tree has no files Then it is returned untouched with no files',
      () {
        final json = {'id': 1};

        final extracted = extractRpcFiles(json);

        expect(extracted.json, same(json));
        expect(extracted.files, isNull);
      },
    );

    test(
      'When extracted files are inserted back Then the tree is restored',
      () {
        final extracted = extractRpcFiles({
          'input': {
            'avatar': avatar,
            'notes': [note],
            'a/b~c': note,
          },
        });

        expect(insertRpcFiles(extracted.json, extracted.files!), {
          'input': {
            'avatar': avatar,
            'notes': [note],
            'a/b~c': note,
          },
        });
      },
    );

    test('When the root itself is a file Then insertion returns it', () {
      expect(insertRpcFiles(null, {'': avatar}), same(avatar));
    });
  });

  group('Given file parts that do not fit the JSON part', () {
    for (final (name, json, pointer) in [
      ('a missing key', <String, Object?>{'id': 1}, '/avatar'),
      ('a non-null value', <String, Object?>{'avatar': 'keep'}, '/avatar'),
      (
        'an index out of range',
        <String, Object?>{
          'notes': <Object?>[null],
        },
        '/notes/1',
      ),
      (
        'a non-numeric index',
        <String, Object?>{
          'notes': <Object?>[null],
        },
        '/notes/x',
      ),
      (
        'a pointer without a slash',
        <String, Object?>{'avatar': null},
        'avatar',
      ),
      ('a path through a scalar', <String, Object?>{'id': 1}, '/id/x'),
    ]) {
      test(
        'When a pointer names $name Then insertion throws a FormatException',
        () {
          expect(
            () => insertRpcFiles(json, {pointer: avatar}),
            throwsFormatException,
          );
        },
      );
    }
  });

  group('Given a DtoFileType with accepted media types', () {
    const type = DtoFileType(contentTypes: ['image/*', 'application/pdf']);

    test('When a type matches exactly or by wildcard Then it is accepted', () {
      expect(type.accepts('image/png'), isTrue);
      expect(type.accepts('Application/PDF; charset=binary'), isTrue);
    });

    test('When a type is not listed Then it is rejected', () {
      expect(type.accepts('text/plain'), isFalse);
      expect(type.accepts('imagex/png'), isFalse);
    });

    test('When no types are listed Then every type is accepted', () {
      expect(const DtoFileType().accepts('text/plain'), isTrue);
    });
  });
}
