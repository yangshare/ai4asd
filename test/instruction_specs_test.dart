import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/content/models/word.dart';
import 'package:ai4asd/core/plan/instruction_specs.dart';
import 'package:ai4asd/core/record/mastery_evaluator.dart';

Word _w(String id, String category, {bool disabled = false}) => Word(
      wordId: id,
      name: id,
      categoryId: category,
      image: 'assets/content/cards/$id.png',
      disabled: disabled,
    );

WordBank _bank() => WordBank([
      WordCategory(categoryId: 'food', name: '食物', words: [
        _w('food_0', 'food'),
        _w('food_1', 'food'),
        _w('food_2', 'food'),
      ]),
      WordCategory(categoryId: 'fruit', name: '水果', words: [
        _w('fruit_0', 'fruit'),
        _w('fruit_1', 'fruit'),
        _w('fruit_2', 'fruit'),
      ]),
      WordCategory(categoryId: 'daily', name: '日常用品', words: [
        _w('daily_0', 'daily'),
        _w('daily_1', 'daily'),
      ]),
    ]);

Map<String, WordStatus> _mastered(WordBank bank) => {
      for (final w in bank.words) w.wordId: WordStatus.mastered,
    };

void main() {
  test('词池为空（全未学）→ 无题目', () {
    final bank = _bank();
    final specs = buildInstructionSpecs(
      day: '2026-12-12',
      steps: 1,
      bank: bank,
      wordStatus: {for (final w in bank.words) w.wordId: WordStatus.unlearned},
      sayWordIds: const [],
    );
    expect(specs, isEmpty);
  });

  test('选 5 条目标、不重复', () {
    final bank = _bank();
    final specs = buildInstructionSpecs(
      day: '2026-12-12',
      steps: 1,
      bank: bank,
      wordStatus: _mastered(bank),
      sayWordIds: const [],
    );
    expect(specs.length, 5);
    expect(specs.map((s) => s.word.wordId).toSet().length, 5);
  });

  test('优先不在认一认列表里的词', () {
    final bank = _bank();
    const say = ['food_0', 'food_1', 'food_2', 'fruit_0', 'fruit_1'];
    final specs = buildInstructionSpecs(
      day: '2026-12-12',
      steps: 1,
      bank: bank,
      wordStatus: _mastered(bank),
      sayWordIds: say,
    );
    final ids = specs.map((s) => s.word.wordId).toList();
    // 非认一认词共 3 个（fruit_2 / daily_0 / daily_1），必须先被选中。
    expect(ids.take(3).toSet(), {'fruit_2', 'daily_0', 'daily_1'});
  });

  test('干扰项不与目标重复、优先异类、全部带图卡', () {
    final bank = _bank();
    final specs = buildInstructionSpecs(
      day: '2026-12-12',
      steps: 1,
      bank: bank,
      wordStatus: _mastered(bank),
      sayWordIds: const [],
    );
    for (final spec in specs) {
      expect(spec.cards.length, 3);
      expect(
        spec.cards.where((w) => w.wordId == spec.word.wordId).length,
        1,
        reason: '正确卡恰好一张',
      );
      expect(spec.cards.map((w) => w.wordId).toSet().length, 3);
      for (final d in spec.cards.where((w) => w.wordId != spec.word.wordId)) {
        expect(d.image, isNotNull);
        expect(d.categoryId, isNot(spec.word.categoryId),
            reason: '异类候选充足时必须优先异类');
      }
    }
  });

  test('同日确定性：两次调用结果一致', () {
    final bank = _bank();
    List<String> snapshot() => buildInstructionSpecs(
          day: '2026-12-12',
          steps: 1,
          bank: bank,
          wordStatus: _mastered(bank),
          sayWordIds: const [],
        )
            .map((s) =>
                '${s.word.wordId}|${s.cards.map((w) => w.wordId).join(",")}')
            .toList();

    expect(snapshot(), snapshot());
  });

  test('指定 targets 时按给定顺序出题（页面按计划出题）', () {
    final bank = _bank();
    final specs = buildInstructionSpecs(
      day: '2026-12-12',
      steps: 1,
      bank: bank,
      wordStatus: _mastered(bank),
      sayWordIds: const [],
      targets: const ['daily_1', 'food_2'],
    );
    expect(specs.map((s) => s.word.wordId), ['daily_1', 'food_2']);
  });

  test('一步：题干与音频', () {
    final bank = _bank();
    final spec = buildInstructionSpecs(
      day: '2026-12-12',
      steps: 1,
      bank: bank,
      wordStatus: _mastered(bank),
      sayWordIds: const [],
      targets: const ['food_0'],
    ).single;
    expect(spec.question, '把food_0给妈妈');
    expect(spec.audio, 'assets/audio/instructions/food_0_1.mp3');
  });

  test('两步：题干与音频换成 _2 版本', () {
    final bank = _bank();
    final spec = buildInstructionSpecs(
      day: '2026-12-12',
      steps: 2,
      bank: bank,
      wordStatus: _mastered(bank),
      sayWordIds: const [],
      targets: const ['food_0'],
    ).single;
    expect(spec.question, '先拿food_0，再给妈妈');
    expect(spec.audio, 'assets/audio/instructions/food_0_2.mp3');
  });

  test('targets 含停用词：跳过停用词', () {
    final bank = WordBank([
      WordCategory(categoryId: 'food', name: '食物', words: [
        _w('food_0', 'food'),
        _w('food_1', 'food', disabled: true),
        _w('food_2', 'food'),
      ]),
    ]);
    final specs = buildInstructionSpecs(
      day: '2026-12-12',
      steps: 1,
      bank: bank,
      wordStatus: _mastered(bank),
      sayWordIds: const [],
      targets: const ['food_0', 'food_1'],
    );
    expect(specs.map((s) => s.word.wordId), ['food_0']);
  });

  test('targets 只含未知 id：返回空且不抛异常', () {
    final bank = _bank();
    final specs = buildInstructionSpecs(
      day: '2026-12-12',
      steps: 1,
      bank: bank,
      wordStatus: _mastered(bank),
      sayWordIds: const [],
      targets: const ['no_such_word'],
    );
    expect(specs, isEmpty);
  });
}
