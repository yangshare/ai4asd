import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/content/models/answer_type.dart';
import 'package:ai4asd/content/models/training_mode.dart';
import 'package:ai4asd/content/models/word.dart';
import 'package:ai4asd/core/audio/audio_assets.dart';
import 'package:ai4asd/features/practice/practice_rounds.dart';
import 'package:ai4asd/features/practice/practice_template.dart';

/// 固定类别夹具：N 个启用词，图/音路径与真实词库同形。
WordCategory categoryOf(int n) => WordCategory(
      categoryId: 'food',
      name: '食物',
      words: [
        for (var i = 0; i < n; i++)
          Word(
            wordId: 'food_$i',
            name: '词$i',
            categoryId: 'food',
            image: 'assets/content/cards/food_$i.png',
            audio: 'assets/audio/words/food_$i.mp3',
          ),
      ],
    );

List<String> allIds(int n) => [for (var i = 0; i < n; i++) 'food_$i'];

void main() {
  test('泛化 tapSelect：10 回合、contentKey=wordId、候选为全部启用词', () {
    final category = categoryOf(4);
    final pool = buildPracticeRounds(
      category: category,
      template: PracticeTemplate.tapSelect,
      selectedWordIds: allIds(4),
      mode: TrainingMode.general,
      rng: Random(7),
    );

    expect(pool.roundPool.length, practiceMaxRounds);
    expect(
      pool.roundPool.map((r) => r.contentKey).toSet(),
      {'food_0', 'food_1', 'food_2', 'food_3'},
    );
    for (final round in pool.roundPool) {
      final word =
          category.words.firstWhere((w) => w.wordId == round.contentKey);
      expect(round.questionCards.length, 4);
      expect(round.questionCards.where((c) => c.isCorrect).length, 1);
      final correct = round.questionCards.singleWhere((c) => c.isCorrect);
      expect(correct.label, word.name);
      expect(round.questionAudios, [word.audio]);
      expect(round.questionString, '哪个是${word.name}？');
    }
  });

  test('泛化 listenTap：questionString 为空、题干音为词音', () {
    final category = categoryOf(4);
    final pool = buildPracticeRounds(
      category: category,
      template: PracticeTemplate.listenTap,
      selectedWordIds: allIds(4),
      mode: TrainingMode.general,
      rng: Random(7),
    );

    expect(pool.roundPool.length, practiceMaxRounds);
    expect(
      pool.roundPool.map((r) => r.contentKey).toSet(),
      {'food_0', 'food_1', 'food_2', 'food_3'},
    );
    for (final round in pool.roundPool) {
      final word =
          category.words.firstWhere((w) => w.wordId == round.contentKey);
      expect(round.questionString, '');
      expect(round.questionAudios, [word.audio]);
      expect(round.questionCards.length, 4);
      expect(round.questionCards.where((c) => c.isCorrect).length, 1);
    }
  });

  test('泛化所选 2 词：10 回合都在 2 词之间', () {
    final category = categoryOf(4);
    final pool = buildPracticeRounds(
      category: category,
      template: PracticeTemplate.tapSelect,
      selectedWordIds: ['food_0', 'food_2'],
      mode: TrainingMode.general,
      rng: Random(7),
    );

    expect(pool.roundPool.length, practiceMaxRounds);
    expect(
      pool.roundPool.map((r) => r.contentKey).toSet(),
      {'food_0', 'food_2'},
    );
    for (final round in pool.roundPool) {
      expect(round.questionCards.length, 4);
    }
  });

  test('泛化所选 ≥10 词：取洗牌后 10 个不同词', () {
    final pool = buildPracticeRounds(
      category: categoryOf(12),
      template: PracticeTemplate.sayWord,
      selectedWordIds: allIds(12),
      mode: TrainingMode.general,
      rng: Random(7),
    );

    expect(pool.roundPool.length, practiceMaxRounds);
    expect(pool.roundPool.map((r) => r.contentKey).toSet().length, 10);
  });

  for (final mode in [TrainingMode.teachEasy, TrainingMode.teachHard]) {
    test('教学(${mode.name})：所选词 × 10 回合、固定顺序、干扰项来自全类别', () {
      final category = categoryOf(4);
      final pool = buildPracticeRounds(
        category: category,
        template: PracticeTemplate.tapSelect,
        selectedWordIds: ['food_2'],
        mode: mode,
        rng: Random(7),
      );

      expect(pool.roundPool.length, practiceMaxRounds);
      final firstLabels =
          pool.roundPool.first.questionCards.map((c) => c.label).toList();
      for (final round in pool.roundPool) {
        expect(round.contentKey, 'food_2');
        expect(round.answerString, '词2');
        expect(round.questionCards.length, 4);
        expect(
          round.questionCards.map((c) => c.label).toList(),
          firstLabels,
          reason: '教学候选卡顺序固定',
        );
        expect(
          round.questionCards.singleWhere((c) => c.isCorrect).label,
          '词2',
        );
      }
    });
  }

  test('易混词：同一题候选卡不与目标词同时出现（tapSelect / listenTap，单边声明双向生效）', () {
    WordCategory confusableCategory() => WordCategory(
          categoryId: 'shape',
          name: '形状',
          words: [
            Word(
              wordId: 'shape_0',
              name: '词0',
              categoryId: 'shape',
              image: 'assets/content/cards/shape_0.png',
              audio: 'assets/audio/words/shape_0.mp3',
              confusables: const ['shape_1'],
            ),
            for (var i = 1; i < 5; i++)
              Word(
                wordId: 'shape_$i',
                name: '词$i',
                categoryId: 'shape',
                image: 'assets/content/cards/shape_$i.png',
                audio: 'assets/audio/words/shape_$i.mp3',
              ),
          ],
        );

    for (final template in [
      PracticeTemplate.tapSelect,
      PracticeTemplate.listenTap,
    ]) {
      final pool = buildPracticeRounds(
        category: confusableCategory(),
        template: template,
        selectedWordIds: [for (var i = 0; i < 5; i++) 'shape_$i'],
        mode: TrainingMode.general,
        rng: Random(7),
      );

      expect(pool.roundPool.length, practiceMaxRounds);
      expect(
        pool.roundPool.map((r) => r.contentKey).toSet(),
        {'shape_0', 'shape_1', 'shape_2', 'shape_3', 'shape_4'},
      );
      for (final round in pool.roundPool) {
        final labels = round.questionCards.map((c) => c.label).toList();
        if (round.contentKey == 'shape_0') {
          expect(
            labels,
            isNot(contains('词1')),
            reason: '${template.id} 目标词 词0 时不得出现易混词 词1：$labels',
          );
          expect(round.questionCards.length, 4);
        } else if (round.contentKey == 'shape_1') {
          expect(
            labels,
            isNot(contains('词0')),
            reason: '${template.id} 目标词 词1 时不得出现易混词 词0：$labels',
          );
          expect(round.questionCards.length, 4);
        } else {
          expect(labels, containsAll(['词0', '词1']));
          expect(round.questionCards.length, 5);
        }
      }
    }
  });

  test('sayWord：单卡、问句音与 extra 保留', () {
    final pool = buildPracticeRounds(
      category: categoryOf(4),
      template: PracticeTemplate.sayWord,
      selectedWordIds: ['food_0'],
      mode: TrainingMode.teachEasy,
      rng: Random(7),
    );

    expect(pool.roundPool.length, practiceMaxRounds);
    for (final round in pool.roundPool) {
      expect(round.templateKey, 'sayWord');
      expect(round.contentKey, 'food_0');
      expect(round.questionString, '这是什么？');
      expect(round.questionAudios, [AudioAssets.questionWhatIsThis]);
      expect(round.questionCards.length, 1);
      expect(round.questionCards.single.isCorrect, isTrue);
      expect(
        round.questionCards.single.url,
        'assets/content/cards/food_0.png',
      );
      expect(round.extra['wordId'], 'food_0');
      expect(round.extra['wordAudio'], 'assets/audio/words/food_0.mp3');
    }
  });

  test('停用词过滤：不进候选卡也不出题', () {
    final category = WordCategory(
      categoryId: 'food',
      name: '食物',
      words: [
        for (var i = 0; i < 4; i++)
          Word(
            wordId: 'food_$i',
            name: '词$i',
            categoryId: 'food',
            image: 'assets/content/cards/food_$i.png',
            audio: 'assets/audio/words/food_$i.mp3',
            disabled: i == 0,
          ),
      ],
    );
    final pool = buildPracticeRounds(
      category: category,
      template: PracticeTemplate.tapSelect,
      selectedWordIds: ['food_0', 'food_1', 'food_2'],
      mode: TrainingMode.general,
      rng: Random(7),
    );

    expect(
      pool.roundPool.map((r) => r.contentKey).toSet(),
      {'food_1', 'food_2'},
    );
    for (final round in pool.roundPool) {
      expect(round.questionCards.length, 3);
      expect(round.questionCards.any((c) => c.label == '词0'), isFalse);
    }
  });

  test('dragDrop：N=2/3/8/9/10 分组 2 / 3 / [3,3,2] / [3,3,3] / [3,3,4]', () {
    final expected = <int, List<int>>{
      2: [2],
      3: [3],
      8: [3, 3, 2],
      9: [3, 3, 3],
      10: [3, 3, 4],
    };
    for (final entry in expected.entries) {
      final n = entry.key;
      final category = categoryOf(n);
      final pool = buildPracticeRounds(
        category: category,
        template: PracticeTemplate.dragDrop,
        selectedWordIds: allIds(n),
        mode: TrainingMode.general,
        rng: Random(n),
      );
      expect(
        pool.roundPool.map((r) => r.questionCards.length).toList(),
        entry.value,
        reason: 'N=$n',
      );
      for (final round in pool.roundPool) {
        expect(round.answerType, AnswerType.region);
        expect(round.destCards.length, round.questionCards.length);
        final questionLabels =
            round.questionCards.map((c) => c.label).toList();
        final destLabels = round.destCards.map((c) => c.label).toList();
        expect(questionLabels.toSet().length, questionLabels.length);
        expect(destLabels.toSet().length, destLabels.length);
        expect(questionLabels.toSet(), destLabels.toSet());
        expect(round.questionCards.every((c) => c.isCorrect), isTrue);
        expect(round.questionCards.every((c) => c.url != null), isTrue);
        expect(round.destCards.every((c) => c.isCorrect), isTrue);
        expect(round.destCards.every((c) => c.url != null), isTrue);
        final groupWordIds = {
          for (final label in destLabels)
            category.words.firstWhere((w) => w.name == label).wordId,
        };
        expect(
          groupWordIds.contains(round.contentKey),
          isTrue,
          reason: 'N=$n contentKey 应属于该组词',
        );
      }
    }
  });

  test('dragDrop：拖卡顺序与目标卡顺序独立', () {
    final pool = buildPracticeRounds(
      category: categoryOf(9),
      template: PracticeTemplate.dragDrop,
      selectedWordIds: allIds(9),
      mode: TrainingMode.general,
      rng: Random(1),
    );
    expect(pool.roundPool.length, 3);

    var anyDiffers = false;
    for (final round in pool.roundPool) {
      final destLabels = round.destCards.map((c) => c.label).toSet();
      final questionLabels = round.questionCards.map((c) => c.label).toSet();
      expect(questionLabels, destLabels);
      final destOrder = round.destCards.map((c) => c.label).join(',');
      final questionOrder = round.questionCards.map((c) => c.label).join(',');
      if (questionOrder != destOrder) anyDiffers = true;
    }
    expect(anyDiffers, isTrue, reason: '至少一回合拖卡顺序与目标卡顺序不同');
  });

  test('dragDrop 教学：单字 1 回合 1 对', () {
    final pool = buildPracticeRounds(
      category: categoryOf(4),
      template: PracticeTemplate.dragDrop,
      selectedWordIds: ['food_1'],
      mode: TrainingMode.teachEasy,
      rng: Random(7),
    );

    expect(pool.roundPool.length, 1);
    final round = pool.roundPool.single;
    expect(round.contentKey, 'food_1');
    expect(round.questionCards.length, 1);
    expect(round.destCards.length, 1);
    expect(round.questionCards.single.label, '词1');
    expect(round.destCards.single.label, '词1');
  });

  test('防御：空选择 / 泛化 1 词 / 教学 2 词 / cardCount<2 → 空池；拖拽不校验 cardCount', () {
    final category = categoryOf(4);

    final emptySelection = buildPracticeRounds(
      category: category,
      template: PracticeTemplate.tapSelect,
      selectedWordIds: const [],
      mode: TrainingMode.general,
      rng: Random(7),
    );
    expect(emptySelection.roundPool, isEmpty);

    final generalOne = buildPracticeRounds(
      category: category,
      template: PracticeTemplate.tapSelect,
      selectedWordIds: ['food_0'],
      mode: TrainingMode.general,
      rng: Random(7),
    );
    expect(generalOne.roundPool, isEmpty);

    final teachTwo = buildPracticeRounds(
      category: category,
      template: PracticeTemplate.tapSelect,
      selectedWordIds: ['food_0', 'food_1'],
      mode: TrainingMode.teachEasy,
      rng: Random(7),
    );
    expect(teachTwo.roundPool, isEmpty);

    final smallCardCount = buildPracticeRounds(
      category: category,
      template: PracticeTemplate.tapSelect,
      selectedWordIds: ['food_0', 'food_1'],
      mode: TrainingMode.general,
      cardCount: 1,
      rng: Random(7),
    );
    expect(smallCardCount.roundPool, isEmpty);

    final dragIgnoresCardCount = buildPracticeRounds(
      category: category,
      template: PracticeTemplate.dragDrop,
      selectedWordIds: ['food_0', 'food_1'],
      mode: TrainingMode.general,
      cardCount: 1,
      rng: Random(7),
    );
    expect(dragIgnoresCardCount.roundPool, isNotEmpty);
  });

  test('固定种子：两次调用结果一致', () {
    List<String> order(int seed) => buildPracticeRounds(
          category: categoryOf(10),
          template: PracticeTemplate.tapSelect,
          selectedWordIds: allIds(10),
          mode: TrainingMode.general,
          rng: Random(seed),
        ).roundPool.map((r) => r.contentKey).toList();

    expect(order(42), order(42));
    expect(order(43), isNot(equals(order(42))));
  });
}
