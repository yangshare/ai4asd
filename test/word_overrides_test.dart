import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/content/models/word.dart';
import 'package:ai4asd/core/plan/plan_models.dart';
import 'package:ai4asd/core/plan/scheduler.dart';
import 'package:ai4asd/core/record/mastery_evaluator.dart';

import 'support/test_data.dart';

void main() {
  test('applyDisabled 标记停用并过滤 ofTier', () {
    final bank = testWordBank();
    final next = applyDisabled(bank, {'food_0', 'FOOD_1', ' not_a_word ', ''});

    expect(next.byId('food_0')!.disabled, isTrue);
    expect(next.byId('food_1')!.disabled, isTrue, reason: '大小写与空白容错');
    expect(next.byId('food_2')!.disabled, isFalse);
    expect(next.words.length, bank.words.length);
    expect(next.ofTier(2).map((w) => w.wordId), isNot(contains('food_0')));
    expect(bank.byId('food_0')!.disabled, isFalse, reason: '原词库不被修改');
  });

  test('applyDisabled 幂等：重复应用结果一致', () {
    final once = applyDisabled(testWordBank(), {'food_0'});
    final twice = applyDisabled(once, {'food_0'});

    expect(twice.byId('food_0')!.disabled, isTrue);
    expect(twice.ofTier(2).length, once.ofTier(2).length);
  });

  test('停用词不进入排课（say 与 instruction）', () {
    final bank = applyDisabled(testWordBank(), {'food_0'});
    final status = {
      for (final w in bank.words) w.wordId: WordStatus.mastered,
    };
    final plan = planFor(
      day: '2026-12-12',
      dayIndex: 1,
      child: ChildState(tier: 2, wordStatus: status),
      recent: const [],
      bank: bank,
      recentCompletions: const [],
    );
    expect(plan.taskOf(TaskType.say)!.items, isNot(contains('food_0')));
    expect(plan.taskOf(TaskType.instruction)!.items, isNot(contains('food_0')));
  });
}
