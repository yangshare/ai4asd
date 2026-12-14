import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/content/models/word.dart';
import 'package:ai4asd/core/progress/progress_models.dart';
import 'package:ai4asd/core/progress/weekly_report.dart';
import 'package:ai4asd/core/record/mastery_evaluator.dart';
import 'package:ai4asd/core/record/practice_event.dart';
import 'package:ai4asd/core/speech/prompt_level.dart';

import 'support/test_data.dart';

const _writer = RuleBasedReportWriter();

WeeklyReportInput _input({
  bool hasAnyEvent = true,
  int completedDays = 5,
  int newMasteredCount = 1,
  String? topCategoryName = '食物',
  List<String> topMasteredWordNames = const ['饼干'],
  String mostActiveCategoryName = '食物',
  List<String> stuckWordNames = const [],
  int mandPCount = 12,
  int mandTotal = 16,
  double? previousSayRate = 0.5,
}) => WeeklyReportInput(
  hasAnyEvent: hasAnyEvent,
  completedDays: completedDays,
  newMasteredCount: newMasteredCount,
  topCategoryName: topCategoryName,
  topMasteredWordNames: topMasteredWordNames,
  mostActiveCategoryName: mostActiveCategoryName,
  stuckWordNames: stuckWordNames,
  mandPCount: mandPCount,
  mandTotal: mandTotal,
  previousSayRate: previousSayRate,
);

PracticeEvent _say(String day, String id, PromptLevel level) => PracticeEvent(
  ts: '${day}T10:00:00.000',
  day: day,
  taskType: 'say',
  targetId: id,
  promptLevel: level,
);

PracticeEvent _mand(String day, PromptLevel level) => PracticeEvent(
  ts: '${day}T10:05:00.000',
  day: day,
  taskType: 'mand',
  targetId: 'r_biscuit',
  promptLevel: level,
  reinforcerId: 'r_biscuit',
);

PracticeEvent _instruction(String day, String id, PromptLevel level) =>
    PracticeEvent(
      ts: '${day}T10:10:00.000',
      day: day,
      taskType: 'instruction',
      targetId: id,
      promptLevel: level,
    );

ProgressSnapshot _snapshot({
  int completedDays = 0,
  List<Word> newlyMastered = const [],
  List<Word> stuck = const [],
  List<WordProgress> words = const [],
}) => ProgressSnapshot(
  today: '2026-12-13',
  summary: WeeklySummary(
    newlyMastered: newlyMastered.length,
    spontaneousCount: 0,
    completedDays: completedDays,
  ),
  sayRateSeries: const [],
  masterySeries: const [],
  words: words,
  newlyMasteredWords: newlyMastered,
  stuckWords: stuck,
);

void main() {
  test('空记录只给一句', () {
    expect(_writer.write(_input(hasAnyEvent: false)), '这周还没有训练记录，先完成一次今日计划吧。');
  });

  test('完整周报按模板拼接', () {
    expect(
      _writer.write(_input()),
      '这周完成 5 天训练，新掌握 1 个词。 '
      '进步最快的是食物，饼干已不用提示。 '
      '主动表达 12 次，主动说出率 75%，比前一周高 25 个百分点。',
    );
  });

  test('零新掌握时提示最活跃类别', () {
    expect(
      _writer.write(
        _input(newMasteredCount: 0, topMasteredWordNames: const []),
      ),
      '这周完成 5 天训练，新掌握 0 个词。 '
      '这周还没有新掌握的词，继续在食物上多练。 '
      '主动表达 12 次，主动说出率 75%，比前一周高 25 个百分点。',
    );
  });

  test('卡住词追加且最多两句', () {
    final text = _writer.write(
      _input(stuckWordNames: const ['杯子', '勺子', '苹果']),
    );
    expect(text, contains('「杯子」「勺子」仍依赖提示，建议先示范一次再等待。'));
    expect(text, isNot(contains('苹果')));
  });

  test('前一周无数据时不提对比', () {
    final text = _writer.write(_input(previousSayRate: null));
    expect(text, endsWith('主动说出率 75%。'));
  });

  test('前一周更高时显示低', () {
    final text = _writer.write(_input(previousSayRate: 1.0));
    expect(text, contains('比前一周低 25 个百分点。'));
  });

  test('无 mand 时不提主动表达', () {
    final text = _writer.write(_input(mandPCount: 0, mandTotal: 0));
    expect(text, isNot(contains('主动表达')));
    expect(text, endsWith('饼干已不用提示。'));
  });

  test('buildWeeklyReportInput：窗口外的记录不算有记录', () {
    final input = buildWeeklyReportInput(
      today: '2026-12-13',
      bank: testWordBank(),
      snapshot: _snapshot(),
      events: [
        _say('2026-12-06', 'food_0', PromptLevel.p), // today-7
        _say('2026-12-14', 'food_0', PromptLevel.p), // 未来
      ],
    );
    expect(input.hasAnyEvent, isFalse);
  });

  test('buildWeeklyReportInput：第 7 天与当天计入窗口', () {
    final input = buildWeeklyReportInput(
      today: '2026-12-13',
      bank: testWordBank(),
      snapshot: _snapshot(),
      events: [
        _say('2026-12-07', 'food_0', PromptLevel.p), // today-6
        _say('2026-12-13', 'food_0', PromptLevel.p), // today
      ],
    );
    expect(input.hasAnyEvent, isTrue);
  });

  test('buildWeeklyReportInput：mand 只统计本周窗口', () {
    final input = buildWeeklyReportInput(
      today: '2026-12-13',
      bank: testWordBank(),
      snapshot: _snapshot(),
      events: [
        _mand('2026-12-06', PromptLevel.p), // 窗口前
        _mand('2026-12-07', PromptLevel.p), // 窗口首日
        _mand('2026-12-13', PromptLevel.e), // 今天
        _mand('2026-12-14', PromptLevel.p), // 未来
      ],
    );
    expect(input.mandPCount, 1);
    expect(input.mandTotal, 2);
  });

  test('buildWeeklyReportInput：前一周无 mand 时 previousSayRate 为 null', () {
    final input = buildWeeklyReportInput(
      today: '2026-12-13',
      bank: testWordBank(),
      snapshot: _snapshot(),
      events: [_mand('2026-12-13', PromptLevel.p)],
    );
    expect(input.previousSayRate, isNull);
  });

  test('buildWeeklyReportInput：前一周窗口边界', () {
    final input = buildWeeklyReportInput(
      today: '2026-12-13',
      bank: testWordBank(),
      snapshot: _snapshot(),
      events: [
        _mand('2026-11-29', PromptLevel.p), // today-14，窗口前
        _mand('2026-11-30', PromptLevel.f), // today-13，窗口首日
        _mand('2026-12-06', PromptLevel.p), // today-7，窗口末日
        _mand('2026-12-07', PromptLevel.p), // 本周
      ],
    );
    expect(input.previousSayRate, 0.5);
  });

  test('buildWeeklyReportInput：新掌握词类别并列时按词库顺序', () {
    final bank = testWordBank();
    final input = buildWeeklyReportInput(
      today: '2026-12-13',
      bank: bank,
      snapshot: _snapshot(
        completedDays: 4,
        newlyMastered: [bank.byId('fruit_0')!, bank.byId('food_0')!],
      ),
      events: [_say('2026-12-13', 'food_0', PromptLevel.p)],
    );
    expect(input.completedDays, 4);
    expect(input.newMasteredCount, 2);
    expect(input.topCategoryName, '食物');
    // 类别胜出后词名只取该类别内的词，不再跨类别凑数。
    expect(input.topMasteredWordNames, ['饼干']);
  });

  test('buildWeeklyReportInput：新掌握词最多的类别胜出', () {
    final bank = testWordBank();
    final input = buildWeeklyReportInput(
      today: '2026-12-13',
      bank: bank,
      snapshot: _snapshot(
        newlyMastered: [
          bank.byId('fruit_1')!,
          bank.byId('fruit_2')!,
          bank.byId('food_0')!,
        ],
      ),
      events: [_say('2026-12-13', 'food_0', PromptLevel.p)],
    );
    expect(input.topCategoryName, '水果');
    expect(input.topMasteredWordNames, ['香蕉', '橘子']);
  });

  test('buildWeeklyReportInput：新掌握词名只取选出类别内的词', () {
    final bank = testWordBank();
    final input = buildWeeklyReportInput(
      today: '2026-12-13',
      bank: bank,
      snapshot: _snapshot(
        // 类别计数：水果 2、食物 1，胜出的是水果。
        // 词库顺序把食物词排在前面，旧实现会把它混进词名。
        newlyMastered: [
          bank.byId('food_0')!,
          bank.byId('fruit_0')!,
          bank.byId('fruit_1')!,
        ],
      ),
      events: [_say('2026-12-13', 'food_0', PromptLevel.p)],
    );
    expect(input.topCategoryName, '水果');
    expect(input.topMasteredWordNames, ['苹果', '香蕉']);
  });

  test('buildWeeklyReportInput：无新掌握词时类别为 null', () {
    final input = buildWeeklyReportInput(
      today: '2026-12-13',
      bank: testWordBank(),
      snapshot: _snapshot(),
      events: [_say('2026-12-13', 'food_0', PromptLevel.p)],
    );
    expect(input.newMasteredCount, 0);
    expect(input.topCategoryName, isNull);
    expect(input.topMasteredWordNames, isEmpty);
  });

  test('buildWeeklyReportInput：最活跃类别按 say/instruction 计数', () {
    final input = buildWeeklyReportInput(
      today: '2026-12-13',
      bank: testWordBank(),
      snapshot: _snapshot(),
      events: [
        _say('2026-12-07', 'food_0', PromptLevel.p),
        _instruction('2026-12-08', 'fruit_0', PromptLevel.p),
        _instruction('2026-12-09', 'fruit_1', PromptLevel.p),
        _instruction('2026-12-10', 'fruit_2', PromptLevel.p),
        _mand('2026-12-10', PromptLevel.p),
      ],
    );
    expect(input.mostActiveCategoryName, '水果');
  });

  test('buildWeeklyReportInput：最活跃类别并列按词库顺序', () {
    final input = buildWeeklyReportInput(
      today: '2026-12-13',
      bank: testWordBank(),
      snapshot: _snapshot(),
      events: [
        _say('2026-12-13', 'fruit_0', PromptLevel.p),
        _say('2026-12-13', 'food_1', PromptLevel.p),
      ],
    );
    expect(input.mostActiveCategoryName, '食物');
  });

  test('buildWeeklyReportInput：窗口外的活动不计入最活跃类别', () {
    final input = buildWeeklyReportInput(
      today: '2026-12-13',
      bank: testWordBank(),
      snapshot: _snapshot(),
      events: [
        _instruction('2026-12-06', 'fruit_0', PromptLevel.p), // 窗口前
        _instruction('2026-12-06', 'fruit_1', PromptLevel.p), // 窗口前
        _say('2026-12-13', 'food_0', PromptLevel.p),
      ],
    );
    expect(input.mostActiveCategoryName, '食物');
  });

  test('buildWeeklyReportInput：停用词不参与最活跃类别', () {
    final bank = testWordBank();
    final input = buildWeeklyReportInput(
      today: '2026-12-13',
      bank: bank,
      snapshot: _snapshot(
        words: [
          WordProgress(
            word: bank.byId('food_0')!,
            categoryName: '食物',
            status: WordStatus.mastered,
            stuck: false,
            disabled: true,
          ),
        ],
      ),
      events: [
        // 停用词的事件更多，但按约束不计入统计。
        _say('2026-12-13', 'food_0', PromptLevel.p),
        _say('2026-12-13', 'food_0', PromptLevel.p),
        _say('2026-12-13', 'fruit_0', PromptLevel.p),
      ],
    );
    expect(input.mostActiveCategoryName, '水果');
  });

  test('buildWeeklyReportInput：无 say/instruction 时取第一个类别', () {
    final input = buildWeeklyReportInput(
      today: '2026-12-13',
      bank: testWordBank(),
      snapshot: _snapshot(),
      events: [_mand('2026-12-13', PromptLevel.p)],
    );
    expect(input.mostActiveCategoryName, '食物');
  });

  test('buildWeeklyReportInput：卡住词取前两个名称', () {
    final bank = testWordBank();
    final input = buildWeeklyReportInput(
      today: '2026-12-13',
      bank: bank,
      snapshot: _snapshot(
        stuck: [
          bank.byId('daily_0')!,
          bank.byId('daily_1')!,
          bank.byId('food_0')!,
        ],
      ),
      events: [_say('2026-12-13', 'food_0', PromptLevel.p)],
    );
    expect(input.stuckWordNames, ['杯子', '勺子']);
  });
}
