import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/content/models/word.dart';
import 'package:ai4asd/core/plan/plan_models.dart';
import 'package:ai4asd/core/plan/reinforcers.dart';
import 'package:ai4asd/core/plan/scheduler.dart';
import 'package:ai4asd/core/record/mastery_evaluator.dart';
import 'package:ai4asd/core/record/practice_event.dart';
import 'package:ai4asd/core/speech/prompt_level.dart';

Word word(String id, String category) => Word(
      wordId: id,
      name: id,
      categoryId: category,
    );

WordBank bank({
  int food = 4,
  int fruit = 4,
}) =>
    WordBank([
      WordCategory(
        categoryId: 'food',
        name: '食物',
        words: [for (var i = 0; i < food; i++) word('food_$i', 'food')],
      ),
      WordCategory(
        categoryId: 'fruit',
        name: '水果',
        words: [for (var i = 0; i < fruit; i++) word('fruit_$i', 'fruit')],
      ),
    ]);

Map<String, WordStatus> statuses(WordBank b, WordStatus status) =>
    {for (final w in b.words) w.wordId: status};

PracticeEvent sayEvent(String day, String target) => PracticeEvent(
      ts: '${day}T10:00:00.000',
      day: day,
      taskType: 'say',
      targetId: target,
      promptLevel: PromptLevel.p,
    );

DailyPlan plan({
  required WordBank b,
  Map<String, WordStatus>? status,
  List<PracticeEvent> recent = const [],
  List<DayCompletion> completions = const [],
  int dayIndex = 1,
  int instructionSteps = 1,
}) =>
    planFor(
      day: '2026-12-12',
      dayIndex: dayIndex,
      child: ChildState(
        tier: 2,
        wordStatus: status ?? statuses(b, WordStatus.unlearned),
      ),
      recent: recent,
      bank: b,
      recentCompletions: completions,
      instructionSteps: instructionSteps,
      rng: math.Random(42),
    );

void main() {
  test('每天必有 mand，且都是三件事', () {
    final p = plan(b: bank());
    expect(p.tasks.length, 3);
    expect(p.taskOf(TaskType.mand), isNotNull);
    expect(p.tasks.where((t) => t.type == TaskType.mand).length, 1);
    expect(p.taskOf(TaskType.mand)!.roundTarget, 8);
    expect(p.taskOf(TaskType.mand)!.reinforcers.length, 3);
  });

  test('8 个未学词 → 选满 8 个，不重复', () {
    final b = bank();
    final p = plan(b: b);
    final items = p.taskOf(TaskType.say)!.items;
    expect(items.length, 8);
    expect(items.toSet().length, 8);
  });

  test('5 学习中 + 3 未学 → 5/3 配比', () {
    final b = bank(food: 5, fruit: 3);
    final status = <String, WordStatus>{
      ...statuses(b, WordStatus.unlearned),
      for (var i = 0; i < 5; i++) 'food_$i': WordStatus.learning,
    };
    final p = plan(b: b, status: status);
    final items = p.taskOf(TaskType.say)!.items;
    final learning = items.where((id) => id.startsWith('food_')).length;
    final unlearned = items.where((id) => id.startsWith('fruit_')).length;
    expect(learning, 5);
    expect(unlearned, 3);
  });

  test('同类别连续不超过 4 个', () {
    final b = bank(food: 5, fruit: 3);
    final p = plan(b: b);
    final items = p.taskOf(TaskType.say)!.items;
    for (var i = 4; i < items.length; i++) {
      final category = b.byId(items[i])!.categoryId;
      final run = items.skip(i - 3).take(4).every(
            (id) => b.byId(id)!.categoryId == category,
          );
      expect(run, isFalse, reason: '位置 $i 出现 5 连排');
    }
  });

  test('连续 3 天未完成 → 次日减 1 个词', () {
    final b = bank();
    final p = plan(
      b: b,
      completions: const [
        DayCompletion(day: '2026-12-09', done: 1, total: 2),
        DayCompletion(day: '2026-12-10', done: 0, total: 2),
        DayCompletion(day: '2026-12-11', done: 1, total: 2),
      ],
    );
    expect(p.taskOf(TaskType.say)!.items.length, 7);
  });

  test('恢复完成 3 天后加回 8 个', () {
    final b = bank();
    final p = plan(
      b: b,
      completions: const [
        DayCompletion(day: '2026-12-01', done: 0, total: 2),
        DayCompletion(day: '2026-12-02', done: 0, total: 2),
        DayCompletion(day: '2026-12-03', done: 0, total: 2),
        DayCompletion(day: '2026-12-09', done: 2, total: 2),
        DayCompletion(day: '2026-12-10', done: 2, total: 2),
        DayCompletion(day: '2026-12-11', done: 2, total: 2),
      ],
    );
    expect(p.taskOf(TaskType.say)!.items.length, 8);
  });

  test('已掌握词 3 天未复习 → 至少抽 1 个复习', () {
    final b = bank();
    final status = <String, WordStatus>{
      ...statuses(b, WordStatus.unlearned),
      'food_0': WordStatus.mastered,
    };
    final p = plan(
      b: b,
      status: status,
      recent: [sayEvent('2026-12-01', 'food_0')],
    );
    expect(p.taskOf(TaskType.say)!.items, contains('food_0'));
  });

  test('全部已掌握且无记录 → 仍有 say 词（复习 1 个），不崩溃', () {
    final b = bank();
    final p = plan(b: b, status: statuses(b, WordStatus.mastered));
    expect(p.taskOf(TaskType.say)!.items.length, 1);
  });

  test('强化学列表按 dayIndex 轮换', () {
    final b = bank();
    final p1 = plan(b: b, dayIndex: 1);
    final p2 = plan(b: b, dayIndex: 2);
    expect(
      p1.taskOf(TaskType.mand)!.reinforcers,
      isNot(equals(p2.taskOf(TaskType.mand)!.reinforcers)),
    );
    expect(defaultReinforcers.length, greaterThan(3));
  });

  test('词库非空必产出 instruction；未学词池为空 → 空 items', () {
    final b = bank();
    final p = plan(b: b);
    final task = p.taskOf(TaskType.instruction);
    expect(task, isNotNull);
    expect(task!.steps, 1);
    expect(task.items, isEmpty, reason: '全未学 → 听指令词池为空');
  });

  test('已掌握词进入听指令：5 个目标不重复、来自词池', () {
    final b = bank();
    final p = plan(b: b, status: statuses(b, WordStatus.mastered));
    final items = p.taskOf(TaskType.instruction)!.items;
    expect(items.length, 5);
    expect(items.toSet().length, 5);
    expect(items.every((id) => b.byId(id) != null), isTrue);
  });

  test('instructionSteps 透传到 PlanTask.steps', () {
    final b = bank();
    final p = plan(b: b, status: statuses(b, WordStatus.mastered), instructionSteps: 2);
    expect(p.taskOf(TaskType.instruction)!.steps, 2);
  });

  test('空词库 → 不抛错，三件事都在，say / instruction 为空', () {
    final b = WordBank(const []);
    final p = plan(b: b);
    expect(p.tasks.length, 3);
    expect(p.taskOf(TaskType.mand), isNotNull);
    expect(p.taskOf(TaskType.mand)!.roundTarget, 8);
    expect(p.taskOf(TaskType.mand)!.reinforcers.length, 3);
    expect(p.taskOf(TaskType.say), isNotNull);
    expect(p.taskOf(TaskType.say)!.items, isEmpty);
    expect(p.taskOf(TaskType.instruction), isNotNull);
    expect(p.taskOf(TaskType.instruction)!.items, isEmpty);
  });

  test('连续 3 天全 P → 生成计划时升为两步', () {
    final b = bank();
    final p = plan(
      b: b,
      status: statuses(b, WordStatus.mastered),
      instructionSteps: 1,
      recent: [
        for (final d in ['2026-12-09', '2026-12-10', '2026-12-11'])
          PracticeEvent(
            ts: '${d}T10:00:00.000',
            day: d,
            taskType: 'instruction',
            targetId: 'food_0',
            promptLevel: PromptLevel.p,
          ),
      ],
    );
    expect(p.taskOf(TaskType.instruction)!.steps, 2);
  });
}
