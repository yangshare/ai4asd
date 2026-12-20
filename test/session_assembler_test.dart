import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/content/models/course_round_set.dart';
import 'package:ai4asd/content/models/training_mode.dart';
import 'package:ai4asd/content/models/training_round.dart';
import 'package:ai4asd/features/training/engine/session_assembler.dart';

/// 构造回合池（走与生产相同的 TrainingRound.fromJson 解析路径）。
///
/// 点选类：每词一回合，候选卡 = 全词表；拖拽类：3 词一组（与旧 mock 工厂同形）。
CourseRoundSet buildPool({
  List<String> templates = const ['tapSelect'],
  List<String> words = const ['白菜', '黄瓜', '南瓜', '辣椒', '土豆', '毛豆'],
}) {
  final rounds = <TrainingRound>[];
  for (final template in templates) {
    if (template == 'dragDrop') {
      for (var i = 0; i + 3 <= words.length; i += 3) {
        final group = words.sublist(i, i + 3);
        rounds.add(TrainingRound.fromJson({
          'templateKey': 'dragDrop',
          'contentKey': group.join('|'),
          'questionString': '把下面的蔬菜拖到对应的篮子里',
          'questionCards': [
            for (final w in group) {'label': w, 'isCorrect': true},
          ],
          'destCards': [
            for (final w in group) {'label': w, 'isCorrect': true},
          ],
          'answerType': 'region',
        }));
      }
      continue;
    }
    for (final word in words) {
      rounds.add(TrainingRound.fromJson({
        'templateKey': template,
        'contentKey': word,
        'questionString': '哪个是$word？',
        'questionCards': [
          for (final w in words) {'label': w, 'isCorrect': w == word},
        ],
        'answerString': word,
        'answerType': 'stringEqual',
      }));
    }
  }
  return CourseRoundSet(
    courseId: '10101',
    categoryId: '101',
    roundPool: rounds,
  );
}

void main() {
  group('SessionAssembler（三档出题策略）', () {
    late CourseRoundSet pool;

    setUp(() {
      pool = buildPool();
    });

    test('教学模式：单内容固定顺序', () {
      final session = SessionAssembler.assemble(
        pool: pool,
        config: TrainingConfig(
          courseId: '10101',
          categoryId: '101',
          mode: TrainingMode.teachEasy,
          selectedContents: const ['白菜'],
          cardCount: 3,
        ),
      );
      expect(session.rounds, isNotEmpty);
      expect(session.rounds.every((r) => r.contentKey == '白菜'), isTrue);
      // 固定顺序：与回合池中的出现顺序一致。
      final poolOrder = pool.roundPool
          .where((r) => r.contentKey == '白菜')
          .map((r) => r.answerString)
          .toList();
      expect(session.rounds.map((r) => r.answerString).toList(), poolOrder);
    });

    test('教学模式：空选择 → 「请选择一个哦！」', () {
      expect(
        () => SessionAssembler.assemble(
          pool: pool,
          config: TrainingConfig(
            courseId: '10101',
            categoryId: '101',
            mode: TrainingMode.teachEasy,
            selectedContents: const [],
          ),
        ),
        throwsA(predicate((e) => e.toString() == '请选择一个哦！')),
      );
    });

    test('泛化模式：内容池 <2 → 「最少选择两个哦！」', () {
      expect(
        () => SessionAssembler.assemble(
          pool: pool,
          config: TrainingConfig(
            courseId: '10101',
            categoryId: '101',
            mode: TrainingMode.general,
            selectedContents: const ['白菜'],
          ),
        ),
        throwsA(predicate((e) => e.toString() == '最少选择两个哦！')),
      );
    });

    test('泛化模式：洗牌后内容集合不变', () {
      final session = SessionAssembler.assemble(
        pool: pool,
        config: TrainingConfig(
          courseId: '10101',
          categoryId: '101',
          mode: TrainingMode.general,
          selectedContents: const ['白菜', '黄瓜', '南瓜'],
          cardCount: 3,
        ),
      );
      expect(session.rounds.length, 3);
      final contents = session.rounds.map((r) => r.contentKey).toSet();
      expect(contents, {'白菜', '黄瓜', '南瓜'});
    });

    test('cardCount=2：2 张候选且恰好 1 张正确', () {
      final session = SessionAssembler.assemble(
        pool: pool,
        config: TrainingConfig(
          courseId: '10101',
          categoryId: '101',
          mode: TrainingMode.teachEasy,
          selectedContents: const ['白菜'],
          cardCount: 2,
        ),
      );
      for (final r in session.rounds) {
        expect(r.questionCards.length, 2);
        expect(r.questionCards.where((c) => c.isCorrect).length, 1);
      }
    });

    test('cardCount=4：4 张候选且恰好 1 张正确', () {
      final session = SessionAssembler.assemble(
        pool: pool,
        config: TrainingConfig(
          courseId: '10101',
          categoryId: '101',
          mode: TrainingMode.teachEasy,
          selectedContents: const ['黄瓜'],
          cardCount: 4,
        ),
      );
      for (final r in session.rounds) {
        expect(r.questionCards.length, 4);
        expect(r.questionCards.where((c) => c.isCorrect).length, 1);
      }
    });

    test('拖拽回合不做候选裁剪（全组语义）', () {
      final dragPool = buildPool(templates: const ['dragDrop']);
      expect(dragPool.roundPool, isNotEmpty);
      final groupKey = dragPool.roundPool.first.contentKey;
      final session = SessionAssembler.assemble(
        pool: dragPool,
        config: TrainingConfig(
          courseId: '10101',
          categoryId: '101',
          mode: TrainingMode.teachEasy,
          selectedContents: [groupKey],
          cardCount: 2,
        ),
      );
      expect(session.rounds, isNotEmpty);
      for (final r in session.rounds) {
        // 区域判定回合：候选卡保持全组（3 张拖卡 + 3 目标槽）。
        expect(r.questionCards.length, 3);
        expect(r.destCards.length, 3);
      }
    });
  });

  group('applyCardCount 模板白名单', () {
    TrainingRound logicRound(String templateKey) => TrainingRound.fromJson({
          'templateKey': templateKey,
          'contentKey': 'r1',
          'questionCards': [
            for (var i = 0; i < 6; i++) {'label': '卡$i', 'isCorrect': i == 0},
          ],
        });

    test('logicClassify / logicChoice / logicOrder / logicMemory 原样返回', () {
      for (final key in [
        'logicClassify',
        'logicChoice',
        'logicOrder',
        'logicMemory'
      ]) {
        final r = logicRound(key);
        final out = SessionAssembler.applyCardCount(r, 2, math.Random(1));
        expect(out.questionCards.length, 6, reason: key);
        expect(SessionAssembler.supportsCardCount(r), isFalse, reason: key);
      }
    });

    test('logicMatch / tapSelect / listenTap 按 cardCount 裁剪', () {
      for (final key in ['logicMatch', 'tapSelect', 'listenTap']) {
        final r = logicRound(key);
        expect(SessionAssembler.supportsCardCount(r), isTrue, reason: key);
        final out = SessionAssembler.applyCardCount(r, 2, math.Random(1));
        expect(out.questionCards.length, 2, reason: key);
        expect(out.questionCards.where((c) => c.isCorrect).length, 1,
            reason: key);
      }
    });
  });

  group('SessionAssembler.allowSingleContent', () {
    test('泛化模式 allowSingleContent=true：1 个内容可开；默认 false 仍抛', () {
      final full = buildPool();
      final single = full.roundPool.take(1).toList();
      final onePool = CourseRoundSet(
        courseId: full.courseId,
        categoryId: full.categoryId,
        roundPool: single,
      );
      final ok = SessionAssembler.assemble(
        pool: onePool,
        config: TrainingConfig(
          courseId: 'x',
          categoryId: 'y',
          mode: TrainingMode.general,
          selectedContents: [single.first.contentKey],
          allowSingleContent: true,
        ),
      );
      expect(ok.rounds.length, 1);
      expect(
        () => SessionAssembler.assemble(
          pool: onePool,
          config: TrainingConfig(
            courseId: 'x',
            categoryId: 'y',
            mode: TrainingMode.general,
            selectedContents: [single.first.contentKey],
          ),
        ),
        throwsA(predicate((e) => e.toString() == '最少选择两个哦！')),
      );
    });
  });
}
