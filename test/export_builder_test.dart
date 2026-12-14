import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/core/eval/eval_models.dart';
import 'package:ai4asd/core/record/export_builder.dart';
import 'package:ai4asd/core/record/practice_event.dart';
import 'package:ai4asd/core/speech/prompt_level.dart';

PracticeEvent _event(String ts, String day) => PracticeEvent(
      ts: ts,
      day: day,
      taskType: 'say',
      targetId: 'food_0',
      promptLevel: PromptLevel.p,
    );

EvalResult _eval(String ts, String day) => EvalResult(
      ts: ts,
      day: day,
      ageBand: '3岁',
      values: List.filled(6, 0.5),
      answers: const {'q1': PromptLevel.p},
    );

void main() {
  test('合并 JSON：字段齐全、按 ts 升序', () {
    final records = [
      _event('2026-12-13T10:00:00.000', '2026-12-13'),
      _event('2026-12-12T10:00:00.000', '2026-12-12'),
    ];
    final evaluations = [
      _eval('2026-12-13T11:00:00.000', '2026-12-13'),
      _eval('2026-12-01T09:00:00.000', '2026-12-01'),
    ];
    final json = buildExportJson(
      records: records,
      evaluations: evaluations,
      exportedAt: '2026-12-13T21:30:00.000',
    );
    final decoded = jsonDecode(json) as Map<String, dynamic>;
    expect(decoded['app'], 'ai4asd');
    expect(decoded['version'], 1);
    expect(decoded['exportedAt'], '2026-12-13T21:30:00.000');

    final exportedRecords = decoded['records'] as List;
    expect(exportedRecords.length, 2);
    expect(exportedRecords.first['day'], '2026-12-12');
    expect(exportedRecords.first['ts'], '2026-12-12T10:00:00.000');
    expect(exportedRecords.first['promptLevel'], 'P');
    expect(exportedRecords.last['day'], '2026-12-13');

    final exportedEvals = decoded['evaluations'] as List;
    expect(exportedEvals.length, 2);
    expect(exportedEvals.first['day'], '2026-12-01');
    expect(exportedEvals.first['answers'], {'q1': 'P'});
    expect(exportedEvals.first['version'], 1);
    expect(exportedEvals.last['day'], '2026-12-13');

    // 纯函数不改变调用方传入的顺序。
    expect(records.first.day, '2026-12-13');
    expect(evaluations.first.day, '2026-12-13');
  });

  test('顶层字段顺序：app/version/exportedAt/records/evaluations', () {
    final json = buildExportJson(
      records: [_event('2026-12-13T10:00:00.000', '2026-12-13')],
      evaluations: [],
      exportedAt: '2026-12-13T21:30:00.000',
    );
    final indexes = [
      '"app"',
      '"version"',
      '"exportedAt"',
      '"records"',
      '"evaluations"',
    ].map(json.indexOf).toList();
    expect(indexes, everyElement(greaterThan(-1)));
    for (var i = 1; i < indexes.length; i++) {
      expect(indexes[i], greaterThan(indexes[i - 1]));
    }
  });
}
