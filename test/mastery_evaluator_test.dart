import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/content/models/word.dart';
import 'package:ai4asd/core/record/mastery_evaluator.dart';
import 'package:ai4asd/core/record/practice_event.dart';
import 'package:ai4asd/core/speech/prompt_level.dart';

PracticeEvent say(String ts, PromptLevel level, {String target = 'w1'}) =>
    PracticeEvent(
      ts: ts,
      day: ts.substring(0, 10),
      taskType: 'say',
      targetId: target,
      promptLevel: level,
    );

void main() {
  test('无记录 → 未学；勾选已会 → 已掌握', () {
    expect(MasteryEvaluator.evaluate('w1', const []), WordStatus.unlearned);
    expect(
      MasteryEvaluator.evaluate('w1', const [], seeded: true),
      WordStatus.mastered,
    );
  });

  test('只有 1 次记录不判掌握', () {
    final events = [say('2026-12-10T10:00:00', PromptLevel.p)];
    expect(MasteryEvaluator.evaluate('w1', events), WordStatus.learning);
  });

  test('连续 2 次 P → 已掌握', () {
    final events = [
      say('2026-12-10T10:00:00', PromptLevel.p),
      say('2026-12-11T10:00:00', PromptLevel.p),
    ];
    expect(MasteryEvaluator.evaluate('w1', events), WordStatus.mastered);
  });

  test('已掌握后连续 2 次 E/F → 回退学习中', () {
    final events = [
      say('2026-12-10T10:00:00', PromptLevel.p),
      say('2026-12-11T10:00:00', PromptLevel.p),
      say('2026-12-12T10:00:00', PromptLevel.e),
      say('2026-12-13T10:00:00', PromptLevel.f),
    ];
    expect(MasteryEvaluator.evaluate('w1', events), WordStatus.learning);
  });

  test('回退过程中插入 1 次 P 会重置失败连续数', () {
    final events = [
      say('2026-12-10T10:00:00', PromptLevel.p),
      say('2026-12-11T10:00:00', PromptLevel.p),
      say('2026-12-12T10:00:00', PromptLevel.e),
      say('2026-12-13T10:00:00', PromptLevel.p),
      say('2026-12-14T10:00:00', PromptLevel.e),
    ];
    expect(MasteryEvaluator.evaluate('w1', events), WordStatus.mastered);
  });

  test('乱序记录按 ts 排序后判定', () {
    // 按输入顺序迭代为 P,F,P,F,P → learning；
    // 按 ts 排序为 P(10),P(11),F(12),P(13),F(14) → mastered。
    final events = [
      say('2026-12-10T10:00:00', PromptLevel.p),
      say('2026-12-12T10:00:00', PromptLevel.f),
      say('2026-12-11T10:00:00', PromptLevel.p),
      say('2026-12-14T10:00:00', PromptLevel.f),
      say('2026-12-13T10:00:00', PromptLevel.p),
    ];
    expect(MasteryEvaluator.evaluate('w1', events), WordStatus.mastered);
  });

  test('只统计 say 任务的记录', () {
    final events = [
      PracticeEvent(
        ts: '2026-12-10T10:00:00',
        day: '2026-12-10',
        taskType: 'mand',
        targetId: 'w1',
        promptLevel: PromptLevel.p,
      ),
      PracticeEvent(
        ts: '2026-12-11T10:00:00',
        day: '2026-12-11',
        taskType: 'mand',
        targetId: 'w1',
        promptLevel: PromptLevel.p,
      ),
    ];
    expect(MasteryEvaluator.evaluate('w1', events), WordStatus.unlearned);
  });

  test('seeded 词 + 单次 E → 仍已掌握（未达回退阈值）', () {
    final events = [say('2026-12-10T10:00:00', PromptLevel.e)];
    expect(
      MasteryEvaluator.evaluate('w1', events, seeded: true),
      WordStatus.mastered,
    );
  });

  test('seeded 词 + 连续 2 次 E/F → 回退学习中', () {
    final events = [
      say('2026-12-10T10:00:00', PromptLevel.e),
      say('2026-12-11T10:00:00', PromptLevel.f),
    ];
    expect(
      MasteryEvaluator.evaluate('w1', events, seeded: true),
      WordStatus.learning,
    );
  });

  test('targetId 过滤：别的词的 say 记录不影响本词', () {
    final events = [
      say('2026-12-10T10:00:00', PromptLevel.p, target: 'w1'),
      say('2026-12-11T10:00:00', PromptLevel.p, target: 'w1'),
    ];
    expect(MasteryEvaluator.evaluate('w2', events), WordStatus.unlearned);
  });

  test('evaluateAll 覆盖全部词', () {
    const words = [
      Word(wordId: 'w1', name: '饼干', categoryId: 'food'),
      Word(wordId: 'w2', name: '苹果', categoryId: 'fruit'),
    ];
    final events = [
      say('2026-12-10T10:00:00', PromptLevel.p, target: 'w1'),
      say('2026-12-11T10:00:00', PromptLevel.p, target: 'w1'),
    ];
    final map = MasteryEvaluator.evaluateAll(words, events, {'w2'});
    expect(map['w1'], WordStatus.mastered);
    expect(map['w2'], WordStatus.mastered);
  });
}
