import 'package:test/test.dart';

import 'support/generator_test_harness.dart';

void main() {
  group('Given a stream procedure with @ResumableStream', () {
    test(
      'When the cursor field has a JSON key Then metadata carries the wire name',
      () async {
        final run = await runModuleBuilder(_source());

        expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
        expect(run.compactOutput, contains("resumeCursorKey: 'event_id'"));
      },
    );

    test('When the cursor field is an int Then generation succeeds', () async {
      final run = await runModuleBuilder(
        _source(annotation: "@ResumableStream(cursor: 'sequence')"),
      );

      expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
      expect(run.compactOutput, contains("resumeCursorKey: 'sequence'"));
    });
  });

  test(
    'Given a stream procedure without @ResumableStream When the builder runs Then metadata has no cursor key',
    () async {
      final run = await runModuleBuilder(_source(annotation: ''));

      expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
      expect(run.compactOutput, isNot(contains('resumeCursorKey')));
    },
  );

  group('Given invalid @ResumableStream declarations', () {
    for (final (name, annotation, returnType, message) in [
      (
        'a unary method',
        "@ResumableStream(cursor: 'eventId')",
        'Future<EventDto>',
        '@ResumableStream on "watch" needs a method that returns Stream<T>.',
      ),
      (
        'scalar events',
        "@ResumableStream(cursor: 'eventId')",
        'Stream<String>',
        'needs DTO stream events, not "String".',
      ),
      (
        'an unknown cursor field',
        "@ResumableStream(cursor: 'missing')",
        'Stream<EventDto>',
        'names cursor "missing", which is not a field of "EventDto".',
      ),
      (
        'a nullable cursor field',
        "@ResumableStream(cursor: 'previousId')",
        'Stream<EventDto>',
        'needs cursor "previousId" to be a non-null String or int, not "String?".',
      ),
      (
        'a non-scalar cursor field',
        "@ResumableStream(cursor: 'at')",
        'Stream<EventDto>',
        'needs cursor "at" to be a non-null String or int, not "DateTime".',
      ),
    ]) {
      test('When it has $name Then the build fails', () async {
        final run = await runModuleBuilder(
          _source(annotation: annotation, returnType: returnType),
        );

        expect(run.succeeded, isFalse);
        expect(run.errors.join('\n'), contains(message));
      });
    }
  });
}

String _source({
  String annotation = "@ResumableStream(cursor: 'eventId')",
  String returnType = 'Stream<EventDto>',
}) =>
    '''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';
import 'package:json_annotation/json_annotation.dart';

part 'example.g.dart';

@Module(controllers: [EventsController])
final class AppModule {
  const AppModule();
}

@Controller('events')
final class EventsController {
  $annotation
  @RpcMethod()
  $returnType watch() => throw UnimplementedError();
}

final class EventDto {
  const EventDto({
    required this.eventId,
    required this.sequence,
    required this.at,
    this.previousId,
  });

  factory EventDto.fromJson(Map<String, Object?> json) =>
      throw UnimplementedError();

  @JsonKey(name: 'event_id')
  final String eventId;
  final int sequence;
  final DateTime at;
  final String? previousId;

  Map<String, Object?> toJson() => const {};
}
''';
