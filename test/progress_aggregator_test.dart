import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/core/plan/plan_models.dart';
import 'package:ai4asd/core/progress/progress_aggregator.dart';
import 'package:ai4asd/core/record/mastery_evaluator.dart';
import 'package:ai4asd/core/record/practice_event.dart';
import 'package:ai4asd/core/speech/prompt_level.dart';

import 'support/test_data.dart';

PracticeEvent _say(String day, String id, PromptLevel level) => PracticeEvent(
  ts: '${day}T10:00:00.000',
  day: day,
  taskType: 'say',
  targetId: id,
  promptLevel: level,
);

PracticeEvent _mand(String day, String id, PromptLevel level) => PracticeEvent(
  ts: '${day}T10:05:00.000',
  day: day,
  taskType: 'mand',
  targetId: id,
  promptLevel: level,
  reinforcerId: id,
);

PracticeEvent _instruction(String day, String id, PromptLevel level) =>
    PracticeEvent(
      ts: '${day}T10:10:00.000',
      day: day,
      taskType: 'instruction',
      targetId: id,
      promptLevel: level,
    );

void main() {
  test('本周：第 7 天计入、第 8 天不计，已会词不计新增', () {
    final summary = ProgressAggregator.weeklySummary(
      today: '2026-12-13',
      bank: testWordBank(),
      events: [
        _say('2026-12-07', 'food_0', PromptLevel.p),
        _say('2026-12-07', 'food_0', PromptLevel.p),
        _say('2026-12-06', 'food_1', PromptLevel.p),
        _say('2026-12-06', 'food_1', PromptLevel.p),
        _mand('2026-12-07', 'r_biscuit', PromptLevel.p),
        _mand('2026-12-06', 'r_biscuit', PromptLevel.p),
      ],
      completions: const [
        DayCompletion(day: '2026-12-07', done: 2, total: 3),
        DayCompletion(day: '2026-12-06', done: 2, total: 3),
      ],
      seededWordIds: const {},
      disabledWordIds: const {},
    );
    expect(summary.newlyMastered, 1); // food_0
    expect(summary.spontaneousCount, 1); // 12-07 only
    expect(summary.completedDays, 1); // 12-07 only
  });

  test('引导期已会词不计新掌握', () {
    final summary = ProgressAggregator.weeklySummary(
      today: '2026-12-13',
      bank: testWordBank(),
      events: const [],
      completions: const [],
      seededWordIds: const {'food_0'},
      disabledWordIds: const {},
    );
    expect(summary.newlyMastered, 0);
  });

  test('未来日期事件不参与统计', () {
    final summary = ProgressAggregator.weeklySummary(
      today: '2026-12-13',
      bank: testWordBank(),
      events: [
        _say('2026-12-14', 'food_0', PromptLevel.p),
        _say('2026-12-14', 'food_0', PromptLevel.p),
        _mand('2026-12-14', 'r_biscuit', PromptLevel.p),
      ],
      completions: const [],
      seededWordIds: const {},
      disabledWordIds: const {},
    );
    expect(summary.newlyMastered, 0);
    expect(summary.spontaneousCount, 0);
  });

  test('主动说出率：无 mand 的日子不产生点', () {
    final series = ProgressAggregator.sayRateSeries(
      today: '2026-12-13',
      events: [
        _mand('2026-12-11', 'r', PromptLevel.p),
        _mand('2026-12-11', 'r', PromptLevel.e),
        _mand('2026-12-11', 'r', PromptLevel.f),
        _mand('2026-12-13', 'r', PromptLevel.p),
        _mand('2026-12-13', 'r', PromptLevel.p),
      ],
    );
    expect(series.map((p) => p.day), ['2026-12-11', '2026-12-13']);
    expect(series[0].value, closeTo(1 / 3, 1e-9));
    expect(series[1].value, 1.0);
  });

  test('累计掌握曲线：空白日沿用前值', () {
    final series = ProgressAggregator.masterySeries(
      today: '2026-12-13',
      bank: testWordBank(),
      events: [
        _say('2026-12-12', 'food_0', PromptLevel.p),
        _say('2026-12-13', 'food_0', PromptLevel.p),
      ],
      seededWordIds: const {},
      disabledWordIds: const {},
    );
    expect(series.length, 30);
    expect(series.first.day, '2026-11-14');
    double valueAt(String day) => series.firstWhere((p) => p.day == day).value;
    expect(valueAt('2026-12-12'), 0);
    expect(valueAt('2026-12-13'), 1);
  });

  test('卡住词：最近 3 次全是 E/F 且当前学习中', () {
    final snapshot = ProgressAggregator.snapshot(
      today: '2026-12-13',
      bank: testWordBank(),
      events: [
        _say('2026-12-10', 'food_0', PromptLevel.e),
        _say('2026-12-11', 'food_0', PromptLevel.f),
        _say('2026-12-12', 'food_0', PromptLevel.e),
        _say('2026-12-10', 'food_1', PromptLevel.p),
        _say('2026-12-11', 'food_1', PromptLevel.e),
        _say('2026-12-12', 'food_1', PromptLevel.f),
        _say('2026-12-11', 'food_2', PromptLevel.e),
        _say('2026-12-12', 'food_2', PromptLevel.f),
      ],
      completions: const [],
      seededWordIds: const {},
      disabledWordIds: const {'food_3'},
    );
    expect(snapshot.stuckWords.map((w) => w.wordId), ['food_0']);
    expect(
      snapshot.words.firstWhere((w) => w.word.wordId == 'food_3').disabled,
      isTrue,
    );
  });

  test('周初已掌握的词不计新掌握', () {
    final summary = ProgressAggregator.weeklySummary(
      today: '2026-12-13',
      bank: testWordBank(),
      events: [
        _say('2026-12-01', 'food_0', PromptLevel.p),
        _say('2026-12-02', 'food_0', PromptLevel.p),
        _say('2026-12-10', 'food_0', PromptLevel.p),
      ],
      completions: const [],
      seededWordIds: const {},
      disabledWordIds: const {},
    );
    expect(summary.newlyMastered, 0);
  });

  test('新掌握词按词库类别顺序输出且不含停用词', () {
    final words = ProgressAggregator.newlyMasteredWords(
      today: '2026-12-13',
      bank: testWordBank(),
      events: [
        _say('2026-12-10', 'fruit_0', PromptLevel.p),
        _say('2026-12-10', 'fruit_0', PromptLevel.p),
        _say('2026-12-11', 'food_1', PromptLevel.p),
        _say('2026-12-11', 'food_1', PromptLevel.p),
        _say('2026-12-12', 'food_2', PromptLevel.p),
        _say('2026-12-12', 'food_2', PromptLevel.p),
      ],
      seededWordIds: const {},
      disabledWordIds: const {'food_2'},
    );
    expect(words.map((w) => w.wordId), ['food_1', 'fruit_0']);
  });

  test('引导期已会词从窗口起点即计入掌握曲线', () {
    final series = ProgressAggregator.masterySeries(
      today: '2026-12-13',
      bank: testWordBank(),
      events: const [],
      seededWordIds: const {'food_0'},
      disabledWordIds: const {},
    );
    expect(series, hasLength(30));
    expect(series.every((p) => p.value == 1), isTrue);
  });

  test('主动说出率只统计近 30 天且忽略未来事件', () {
    final series = ProgressAggregator.sayRateSeries(
      today: '2026-12-13',
      events: [
        _mand('2026-11-13', 'r', PromptLevel.p), // 窗口前一天
        _mand('2026-11-14', 'r', PromptLevel.e), // 窗口首日
        _mand('2026-12-14', 'r', PromptLevel.p), // 未来
      ],
    );
    expect(series.map((p) => p.day), ['2026-11-14']);
    expect(series.single.value, 0);
  });

  test('掌握曲线忽略未来事件', () {
    final series = ProgressAggregator.masterySeries(
      today: '2026-12-13',
      bank: testWordBank(),
      events: [
        _say('2026-12-14', 'food_0', PromptLevel.p),
        _say('2026-12-14', 'food_0', PromptLevel.p),
      ],
      seededWordIds: const {},
      disabledWordIds: const {},
    );
    expect(series.last.value, 0);
  });

  test('曲线支持自定义天数', () {
    final series = ProgressAggregator.masterySeries(
      today: '2026-12-13',
      bank: testWordBank(),
      events: const [],
      seededWordIds: const {},
      disabledWordIds: const {},
      days: 7,
    );
    expect(series, hasLength(7));
    expect(series.first.day, '2026-12-07');
    expect(series.last.day, '2026-12-13');
  });

  test('卡住词按最近非 P 事件降序', () {
    final words = ProgressAggregator.stuckWords(
      today: '2026-12-13',
      bank: testWordBank(),
      events: [
        _say('2026-12-09', 'food_0', PromptLevel.e),
        _say('2026-12-10', 'food_0', PromptLevel.e),
        _say('2026-12-12', 'food_0', PromptLevel.f),
        _say('2026-12-09', 'food_1', PromptLevel.e),
        _say('2026-12-10', 'food_1', PromptLevel.f),
        _say('2026-12-11', 'food_1', PromptLevel.e),
      ],
      seededWordIds: const {},
      disabledWordIds: const {},
    );
    expect(words.map((w) => w.wordId), ['food_0', 'food_1']);
  });

  test('卡住词排序只看 say 事件', () {
    final words = ProgressAggregator.stuckWords(
      today: '2026-12-13',
      bank: testWordBank(),
      events: [
        _say('2026-12-09', 'food_0', PromptLevel.e),
        _say('2026-12-10', 'food_0', PromptLevel.e),
        _say('2026-12-12', 'food_0', PromptLevel.f),
        _say('2026-12-09', 'food_1', PromptLevel.e),
        _say('2026-12-10', 'food_1', PromptLevel.f),
        _say('2026-12-11', 'food_1', PromptLevel.e),
        // 更晚的非 P instruction 事件不应影响 say 口径的排序。
        _instruction('2026-12-13', 'food_1', PromptLevel.f),
      ],
      seededWordIds: const {},
      disabledWordIds: const {},
    );
    expect(words.map((w) => w.wordId), ['food_0', 'food_1']);
  });

  test('掌握曲线不统计停用词', () {
    final series = ProgressAggregator.masterySeries(
      today: '2026-12-13',
      bank: testWordBank(),
      events: [
        _say('2026-12-12', 'food_0', PromptLevel.p),
        _say('2026-12-13', 'food_0', PromptLevel.p),
        _say('2026-12-12', 'food_1', PromptLevel.p),
        _say('2026-12-13', 'food_1', PromptLevel.p),
      ],
      seededWordIds: const {},
      disabledWordIds: const {'food_0'},
    );
    expect(series.last.value, 1); // 只计入未停用的 food_1
  });

  test('停用词不进入卡住词', () {
    final snapshot = ProgressAggregator.snapshot(
      today: '2026-12-13',
      bank: testWordBank(),
      events: [
        _say('2026-12-10', 'food_0', PromptLevel.e),
        _say('2026-12-11', 'food_0', PromptLevel.f),
        _say('2026-12-12', 'food_0', PromptLevel.e),
      ],
      completions: const [],
      seededWordIds: const {},
      disabledWordIds: const {'food_0'},
    );
    final progress = snapshot.words.firstWhere(
      (w) => w.word.wordId == 'food_0',
    );
    expect(progress.status, WordStatus.learning);
    expect(progress.disabled, isTrue);
    expect(progress.stuck, isFalse);
    expect(snapshot.stuckWords, isEmpty);
  });
}
