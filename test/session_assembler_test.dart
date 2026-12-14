import 'package:flutter_test/flutter_test.dart';
import 'package:ai4asd/content/models/course_round_set.dart';
import 'package:ai4asd/content/mock/mock_content_repository.dart';
import 'package:ai4asd/content/models/training_mode.dart';
import 'package:ai4asd/content/models/training_round.dart';
import 'package:ai4asd/features/training/engine/session_assembler.dart';

/// 构造一个 6 词纯 tapSelect 的回合池（走与生产相同的 fromJson 解析路径）。
CourseRoundSet buildPool({
  List<String> templates = const ['tapSelect'],
  List<String> words = const ['白菜', '黄瓜', '南瓜', '辣椒', '土豆', '毛豆'],
}) {
  final course = MockCourseData(
    courseId: '10101',
    categoryId: '101',
    name: '蔬菜',
    words: words,
    roundTemplates: templates,
    questionPattern: '哪个是{word}？',
  );
  final roundMaps = MockRoundFactory.generateRounds(course);
  return CourseRoundSet(
    courseId: '10101',
    categoryId: '101',
    roundPool: roundMaps.map(TrainingRound.fromJson).toList(),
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
}
