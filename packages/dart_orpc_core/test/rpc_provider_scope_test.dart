import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:test/test.dart';

final class _Resource implements RpcInitializable, RpcDisposable {
  _Resource(
    this.name,
    this.log, {
    this.failInit = false,
    this.failDispose = false,
  });

  final String name;
  final List<String> log;
  final bool failInit;
  final bool failDispose;

  @override
  Future<void> onInit() async {
    log.add('init $name');
    if (failInit) throw StateError('init $name failed');
  }

  @override
  void dispose() {
    log.add('dispose $name');
    if (failDispose) throw StateError('dispose $name failed');
  }
}

final class _Plain {}

void main() {
  late List<String> log;

  setUp(() => log = []);

  group('Given an RpcProviderScope', () {
    test(
      'When instances are owned then each initializes as it is owned',
      () async {
        final scope = RpcProviderScope();

        await scope.own(_Resource('a', log));
        log.add('built b');
        await scope.own(_Resource('b', log));

        expect(log, ['init a', 'built b', 'init b']);
      },
    );

    test(
      'When an instance has no lifecycle then it is returned as is',
      () async {
        final plain = _Plain();

        expect(await RpcProviderScope().own(plain), same(plain));
      },
    );

    test(
      'When disposed then owned instances dispose in reverse, once',
      () async {
        final scope = RpcProviderScope();
        await scope.own(_Resource('a', log));
        await scope.own(_Resource('b', log));
        log.clear();

        await Future.wait([scope.dispose(), scope.dispose()]);

        expect(log, ['dispose b', 'dispose a']);
      },
    );

    test('When owning after dispose then it throws', () async {
      final scope = RpcProviderScope();
      await scope.dispose();

      expect(() => scope.own(_Plain()), throwsStateError);
    });
  });

  group('Given RpcProviderScope.build', () {
    test('When the build succeeds then its result is returned and nothing is '
        'disposed', () async {
      final result = await RpcProviderScope.build((scope) async {
        await scope.own(_Resource('a', log));
        return 42;
      });

      expect(result, 42);
      expect(log, ['init a']);
    });

    test('When an init fails then what was built is disposed in reverse and '
        'the init error is rethrown', () async {
      final build = RpcProviderScope.build((scope) async {
        await scope.own(_Resource('a', log));
        await scope.own(_Resource('b', log, failInit: true));
        await scope.own(_Resource('c', log));
      });

      await expectLater(
        build,
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            'init b failed',
          ),
        ),
      );
      expect(log, ['init a', 'init b', 'dispose b', 'dispose a']);
    });

    test(
      'When rollback disposal fails then the build error still wins',
      () async {
        final build = RpcProviderScope.build((scope) async {
          await scope.own(_Resource('a', log, failDispose: true));
          throw const FormatException('build failed');
        });

        await expectLater(build, throwsFormatException);
        expect(log, ['init a', 'dispose a']);
      },
    );
  });
}
