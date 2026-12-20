import 'package:flutter_test/flutter_test.dart';
import 'package:ai4asd/content/models/practice_course.dart';
import 'package:ai4asd/content/models/training_mode.dart';
import 'package:ai4asd/content/models/training_round.dart';
import 'package:ai4asd/features/practice/practice_logic_rounds.dart';
import 'package:ai4asd/features/training/engine/session_assembler.dart';

List<TrainingRound> _rounds() => [
      for (var i = 1; i <= 3; i++)
        TrainingRound.fromJson({
          'templateKey': 'logicChoice',
          'contentKey': '20117-0$i',
          'questionString': '哪个不是水果？',
          'questionAudio': 'assets/audio/courses/logic_x.mp3',
          'questionCards': [
            {'label': '苹果', 'url': 'a.png', 'isCorrect': true},
            {'label': '汽车', 'url': 'b.png'},
            {'label': '香蕉', 'url': 'c.png'},
          ],
        }),
    ];

void main() {
  test('buildLogicRounds：categoryId=courseId，roundPool 原样保留', () {
    final pool = buildLogicRounds(courseId: '20117', rounds: _rounds());
    expect(pool.courseId, 'practice-logic-20117');
    expect(pool.categoryId, '20117');
    expect(pool.roundPool.length, 3);
  });

  test('logicTrainingConfig：general、selectedContents=全部 contentKey、cardCount 默认 3', () {
    final config = logicTrainingConfig(courseId: '20117', rounds: _rounds());
    expect(config.mode, TrainingMode.general);
    expect(config.selectedContents, ['20117-01', '20117-02', '20117-03']);
    expect(config.cardCount, 3);
    expect(config.categoryId, '20117');
    expect(config.courseId, 'practice-logic-20117');
  });

  test('assemble 后逻辑回合全部进入会话且选项数不被裁剪', () {
    final rounds = _rounds();
    final session = SessionAssembler.assemble(
      pool: buildLogicRounds(courseId: '20117', rounds: rounds),
      config: logicTrainingConfig(courseId: '20117', rounds: rounds, cardCount: 2),
    );
    expect(session.rounds.length, 3);
    // cardCount=2 不得裁掉 logicChoice 的选项（白名单外原样保留 3 张）。
    expect(session.rounds.every((r) => r.questionCards.length == 3), isTrue);
  });

  test('空题池：buildLogicRounds 与 logicTrainingConfig 不崩溃且为空', () {
    final pool = buildLogicRounds(courseId: '20117', rounds: const []);
    expect(pool.roundPool, isEmpty);
    expect(pool.courseId, 'practice-logic-20117');

    final config = logicTrainingConfig(courseId: '20117', rounds: const []);
    expect(config.selectedContents, isEmpty);
    expect(config.cardCount, 3);
    expect(config.mode, TrainingMode.general);
  });

  test('logicRoundsForContent 只保留指定回合且保持顺序', () {
    final rounds = [
      for (final key in ['20117-01', '20117-02', '20117-03'])
        TrainingRound.fromJson({
          'templateKey': 'logicChoice',
          'contentKey': key,
          'questionString': '哪个不是水果？',
          'questionCards': [
            {'label': '苹果', 'url': 'a.png', 'isCorrect': true},
            {'label': '汽车', 'url': 'b.png'},
          ],
        }),
    ];
    const content = LogicContent(
      id: 'c1',
      label: '前后',
      roundKeys: ['20117-03', '20117-01'],
    );
    expect(
      logicRoundsForContent(rounds, content).map((r) => r.contentKey).toList(),
      ['20117-01', '20117-03'],
    );
    expect(
      logicRoundsForContent(
        rounds,
        const LogicContent(id: 'c', label: 'l', roundKeys: ['none']),
      ),
      isEmpty,
    );
  });

  test('logicContentById 命中与未命中', () {
    const contents = [
      LogicContent(id: 'c1', label: '前后', roundKeys: ['a']),
      LogicContent(id: 'c2', label: '左右', roundKeys: ['b']),
    ];
    expect(logicContentById(contents, 'c2')!.label, '左右');
    expect(logicContentById(contents, 'c9'), isNull);
    expect(logicContentById(contents, null), isNull);
  });

  test('logicTrainingConfig 允许单题（allowSingleContent=true）', () {
    final rounds = _rounds().take(1).toList();
    final config = logicTrainingConfig(courseId: '20119', rounds: rounds);
    expect(config.allowSingleContent, isTrue);
    final session = SessionAssembler.assemble(
      pool: buildLogicRounds(courseId: '20119', rounds: rounds),
      config: config,
    );
    expect(session.rounds.length, 1);
  });
}
