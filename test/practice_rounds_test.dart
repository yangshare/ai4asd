import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/content/models/answer_type.dart';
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

void main() {
  test('sayWord：每词 1 回合、单卡、问句音与 extra 正确', () {
    final category = categoryOf(4);
    final pool = buildPracticeRounds(
      category: category,
      template: PracticeTemplate.sayWord,
      cardCount: 3,
      rng: Random(7),
    );

    expect(pool.courseId, 'practice-food-sayWord');
    expect(pool.categoryId, 'food');
    expect(pool.roundPool.length, 4);
    for (final round in pool.roundPool) {
      final word =
          category.words.firstWhere((w) => w.name == round.answerString);
      expect(round.templateKey, 'sayWord');
      expect(round.contentKey, practiceContentKey);
      expect(round.questionString, '这是什么？');
      expect(round.questionAudios, [AudioAssets.questionWhatIsThis]);
      expect(round.questionCards.length, 1);
      expect(round.questionCards.single.isCorrect, isTrue);
      expect(round.questionCards.single.url, word.image);
      expect(round.extra['wordId'], word.wordId);
      expect(round.extra['wordAudio'], word.audio);
    }
  });

  for (final template in [
    PracticeTemplate.listenTap,
    PracticeTemplate.tapSelect,
  ]) {
    test('${template.id}：N 回合、候选为全部启用词、题干音为词音', () {
      final category = categoryOf(4);
      final pool = buildPracticeRounds(
        category: category,
        template: template,
        cardCount: 3,
        rng: Random(3),
      );

      expect(pool.roundPool.length, 4);
      for (final round in pool.roundPool) {
        final word =
            category.words.firstWhere((w) => w.name == round.answerString);
        expect(round.questionCards.length, 4);
        expect(round.questionCards.where((c) => c.isCorrect).length, 1);
        expect(round.questionCards.every((c) => c.url != null), isTrue);
        expect(round.questionAudios, [word.audio]);
        expect(
          round.questionString,
          template == PracticeTemplate.tapSelect
              ? '哪个是${word.name}？'
              : '',
        );
      }
    });
  }

  test('dragDrop：3 词分组，余 1 并入上一组（2/3/8/9/10）', () {
    final expected = <int, List<int>>{
      2: [2],
      3: [3],
      8: [3, 3, 2],
      9: [3, 3, 3],
      10: [3, 3, 4],
    };
    for (final entry in expected.entries) {
      final pool = buildPracticeRounds(
        category: categoryOf(entry.key),
        template: PracticeTemplate.dragDrop,
        cardCount: 3,
        rng: Random(entry.key),
      );
      expect(
        pool.roundPool.map((r) => r.questionCards.length).toList(),
        entry.value,
        reason: 'N=${entry.key}',
      );
      for (final round in pool.roundPool) {
        expect(round.answerType, AnswerType.region);
        expect(round.contentKey, practiceContentKey);
        expect(round.destCards.length, round.questionCards.length);
        expect(round.destCards.every((c) => c.isCorrect), isTrue);
        expect(round.destCards.every((c) => c.url != null), isTrue);
        expect(round.questionCards.every((c) => c.isCorrect), isTrue);
      }
    }
  });

  test('dragDrop：拖卡顺序独立洗牌，与目标卡顺序不同', () {
    final pool = buildPracticeRounds(
      category: categoryOf(9),
      template: PracticeTemplate.dragDrop,
      cardCount: 3,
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

  test('停用词过滤：回合数与候选卡同步减少', () {
    final category = WordCategory(
      categoryId: 'food',
      name: '食物',
      words: [
        for (var i = 0; i < 4; i++)
          Word(
            wordId: 'food_$i',
            name: '词$i',
            categoryId: 'food',
            disabled: i < 2,
          ),
      ],
    );
    final pool = buildPracticeRounds(
      category: category,
      template: PracticeTemplate.tapSelect,
      cardCount: 2,
      rng: Random(1),
    );

    expect(pool.roundPool.length, 2);
    for (final round in pool.roundPool) {
      expect(round.questionCards.length, 2);
      expect(round.questionCards.any((c) => c.label == '词0'), isFalse);
    }
  });

  test('可用词 < 2：返回空池', () {
    final pool = buildPracticeRounds(
      category: categoryOf(1),
      template: PracticeTemplate.sayWord,
      cardCount: 1,
    );
    expect(pool.roundPool, isEmpty);
  });

  test('固定种子：两次调用结果一致；不同种子结果不同', () {
    List<String?> order(int seed) => buildPracticeRounds(
          category: categoryOf(10),
          template: PracticeTemplate.tapSelect,
          cardCount: 3,
          rng: Random(seed),
        ).roundPool.map((r) => r.answerString).toList();

    expect(order(42), order(42));
    expect(order(43), isNot(equals(order(42))));
  });

  test('practiceCardCount = min(3, N)', () {
    expect(practiceCardCount(categoryOf(2)), 2);
    expect(practiceCardCount(categoryOf(3)), 3);
    expect(practiceCardCount(categoryOf(10)), 3);
  });

  test('4 种题型：每回合候选卡与目标卡 label 唯一', () {
    final category = categoryOf(10);
    for (final template in [
      PracticeTemplate.sayWord,
      PracticeTemplate.listenTap,
      PracticeTemplate.tapSelect,
      PracticeTemplate.dragDrop,
    ]) {
      final pool = buildPracticeRounds(
        category: category,
        template: template,
        cardCount: practiceCardCount(category),
        rng: Random(7),
      );

      expect(pool.roundPool, isNotEmpty, reason: '${template.id} 未生成回合');
      for (final round in pool.roundPool) {
        final questionLabels = round.questionCards.map((c) => c.label).toList();
        expect(
          questionLabels.toSet().length,
          questionLabels.length,
          reason: '${template.id} 候选卡 label 重复：$questionLabels',
        );
        if (template == PracticeTemplate.dragDrop) {
          final destLabels = round.destCards.map((c) => c.label).toList();
          expect(
            destLabels.toSet().length,
            destLabels.length,
            reason: '${template.id} 目标卡 label 重复：$destLabels',
          );
          expect(
            questionLabels.toSet(),
            destLabels.toSet(),
            reason: '${template.id} 候选卡与目标卡集合不一致',
          );
        }
      }
    }
  });
}
