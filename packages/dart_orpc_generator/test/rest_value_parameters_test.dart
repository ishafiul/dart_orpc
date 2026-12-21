import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:test/test.dart';

import 'support/generator_test_harness.dart';

void main() {
  group('Given @QueryParam parameters of enum, DateTime and List types', () {
    late GeneratorBuilderRun run;

    setUpAll(() async {
      run = await runModuleBuilder(_queryParameterSource);
    });

    test('When the builder runs Then the output is valid Dart', () {
      expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
      expect(parseString(content: run.generatedOutput).errors, isEmpty);
    });

    test('When the builder runs Then an enum decodes by its JSON value', () {
      expect(
        run.compactOutput,
        contains(
          "final status = decodeRestValue(rawValue: lookupRestQueryParameter(request, 'status', route: 'GET /tasks'), "
          "codec: const RestValueCodec.oneOf({ 'open': Status.open, "
          "'on_hold': Status.onHold, 'done': Status.done}),",
        ),
      );
    });

    test('When the builder runs Then a nullable DateTime is optional', () {
      expect(
        run.compactOutput,
        contains(
          "final since = decodeOptionalRestValue(rawValue: lookupRestQueryParameter(request, 'since', route: 'GET /tasks'), "
          'codec: RestValueCodec.dateTime,',
        ),
      );
    });

    test('When the builder runs Then a list reads every repeated value', () {
      expect(
        run.compactOutput,
        contains(
          "final ids = decodeRestValues(rawValues: request.queryParametersAll['id'], "
          'codec: RestValueCodec.integer,',
        ),
      );
      expect(
        run.compactOutput,
        contains(
          "final statuses = decodeOptionalRestValues(rawValues: request.queryParametersAll['statuses'],",
        ),
      );
    });

    test('When the builder runs Then the metadata describes each value', () {
      final output = run.compactOutput;
      expect(
        output,
        contains(
          "wireName: 'status', source: ProcedureParameterSourceKind.query, "
          "typeCode: 'Status', "
          "valueType: DtoEnumType(['open', 'on_hold', 'done'])),",
        ),
      );
      expect(
        output,
        contains(
          "typeCode: 'DateTime?', valueType: DtoStringType(), "
          'format: DtoStringFormat.dateTime),',
        ),
      );
      expect(
        output,
        contains(
          "typeCode: 'List<int>', valueType: DtoListType(DtoIntegerType())),",
        ),
      );
    });
  });

  group('Given DTO fields bound to REST values', () {
    late GeneratorBuilderRun run;

    setUpAll(() async {
      run = await runModuleBuilder(_dtoFieldSource);
    });

    test('When the builder runs Then the output is valid Dart', () {
      expect(run.succeeded, isTrue, reason: run.errors.join('\n'));
      expect(parseString(content: run.generatedOutput).errors, isEmpty);
    });

    test('When the builder runs Then enum fields receive their JSON value', () {
      expect(
        run.compactOutput,
        contains(
          "rawInput['priority'] = decodeOptionalRestValue("
          "rawValue: lookupRestQueryParameter(request, 'priority', route: 'GET /tasks'), "
          "codec: const RestValueCodec.oneOf({'1': 1, '2': 2}),",
        ),
      );
    });

    test(
      'When the builder runs Then DateTime fields stay text for the DTO',
      () {
        expect(
          run.compactOutput,
          contains(
            "rawInput['dueBefore'] = decodeRestValue("
            "rawValue: lookupRestQueryParameter(request, 'dueBefore', route: 'GET /tasks'), "
            'codec: RestValueCodec.dateTimeText,',
          ),
        );
      },
    );

    test('When a field has a default Then it may be absent', () {
      expect(
        run.compactOutput,
        contains(
          "rawInput['limit'] = decodeOptionalRestValue("
          "rawValue: lookupRestQueryParameter(request, 'limit', route: 'GET /tasks'), "
          'codec: RestValueCodec.integer,',
        ),
      );
    });

    test('When a field has a default Then the metadata carries it, its '
        'constraints and that it is optional', () {
      expect(
        run.compactOutput,
        contains(
          "wireName: 'limit', source: ProcedureParameterSourceKind.query, "
          "typeCode: 'int', required: false, "
          'constraints: DtoFieldConstraints(min: 1, max: 100), '
          'defaultValue: 20)',
        ),
      );
    });

    test('When a field is required Then the metadata leaves it implied', () {
      expect(
        run.compactOutput,
        contains(
          "wireName: 'tags', source: ProcedureParameterSourceKind.query, "
          "typeCode: 'List<String>', valueType: DtoListType(DtoStringType())),",
        ),
      );
    });

    test('When the builder runs Then list fields read repeated values', () {
      expect(
        run.compactOutput,
        contains(
          "rawInput['tags'] = decodeRestValues("
          "rawValues: request.queryParametersAll['tags'], "
          'codec: RestValueCodec.string,',
        ),
      );
    });
  });

  group('Given an unsupported REST value', () {
    for (final (description, source, message) in [
      (
        'a list @PathParam',
        _pathParameter('List<String> ids'),
        'only supports String, int, double, bool, DateTime, or an enum '
            'parameter types for @PathParam',
      ),
      (
        'a list of nullable values',
        _queryParameter('List<int?> ids'),
        'or a List of those parameter types for @QueryParam',
      ),
      (
        'a map',
        _queryParameter('Map<String, String> filter'),
        'or a List of those parameter types for @QueryParam',
      ),
      (
        'an enum with a value field',
        _queryParameter('Coded coded'),
        'uses enum "Coded", whose @JsonEnum(valueField:) cannot be described',
      ),
    ]) {
      test('When it is $description Then generation fails', () async {
        final run = await runModuleBuilder(source);

        expect(run.succeeded, isFalse);
        expect(run.errors.join('\n'), contains(message));
      });
    }
  });
}

const _queryParameterSource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';
import 'package:json_annotation/json_annotation.dart';

part 'example.g.dart';

@JsonEnum(fieldRename: FieldRename.snake)
enum Status { open, onHold, done }

@Module(controllers: [TaskController])
final class AppModule {
  const AppModule();
}

@Controller('task')
final class TaskController {
  @RpcMethod(path: RestMapping.get('/tasks'))
  int count(
    @QueryParam() Status status,
    @QueryParam() DateTime? since,
    @QueryParam('id') List<int> ids,
    @QueryParam() List<Status>? statuses,
  ) => ids.length;
}
''';

const _dtoFieldSource = r'''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';
import 'package:dart_orpc_core/dart_orpc_core.dart';
import 'package:json_annotation/json_annotation.dart';
import 'package:luthor/luthor.dart';

part 'example.g.dart';

enum Priority {
  @JsonValue(1)
  low,
  @JsonValue(2)
  high,
}

@Module(controllers: [TaskController])
final class AppModule {
  const AppModule();
}

@Controller('task')
final class TaskController {
  @RpcMethod(path: RestMapping.get('/tasks'))
  int search(@RpcInput() SearchTasksDto input) => input.tags.length;
}

final class SearchTasksDto {
  const SearchTasksDto({
    required this.dueBefore,
    required this.tags,
    this.priority,
    @HasMin(1) @HasMax(100) this.limit = 20,
  });

  factory SearchTasksDto.fromJson(Object? json) {
    final object = expectJsonObject(json, context: 'SearchTasksDto');
    return SearchTasksDto(
      dueBefore: DateTime.parse(object['dueBefore']! as String),
      tags: (object['tags']! as List).cast<String>(),
    );
  }

  final DateTime dueBefore;
  final List<String> tags;
  final Priority? priority;
  final int limit;

  JsonObject toJson() => {
    'dueBefore': dueBefore.toIso8601String(),
    'tags': tags,
  };
}
''';

String _pathParameter(String declaration) => _parameterSource(
  "path: RestMapping.get('/tasks/:ids')",
  '@PathParam() $declaration',
);

String _queryParameter(String declaration) => _parameterSource(
  "path: RestMapping.get('/tasks')",
  '@QueryParam() $declaration',
);

String _parameterSource(String mapping, String parameter) =>
    '''
library example;

import 'package:dart_orpc_annotations/dart_orpc_annotations.dart';
import 'package:json_annotation/json_annotation.dart';

part 'example.g.dart';

@JsonEnum(valueField: 'code')
enum Coded {
  a('A');

  const Coded(this.code);

  final String code;
}

@Module(controllers: [TaskController])
final class AppModule {
  const AppModule();
}

@Controller('task')
final class TaskController {
  @RpcMethod($mapping)
  int count($parameter) => 0;
}
''';
