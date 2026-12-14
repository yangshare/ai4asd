import 'dart:math' as math;

import '../../content/models/course_round_set.dart';
import '../../content/models/training_round.dart';
import '../../content/models/word.dart';
import '../../core/audio/audio_assets.dart';
import 'practice_template.dart';

/// 补练回合共用的内容键（SessionAssembler 教学模式按它筛选）。
const String practiceContentKey = 'practice';

/// 拖拽回合题干（图图配对，不要求识字）。
const String practiceDragQuestion = '把图片拖到一样的位置';

/// 类别内可用词（已应用停用词覆盖后 `!disabled` 的词）。
List<Word> practiceUsableWords(WordCategory category) =>
    category.words.where((w) => !w.disabled).toList();

/// 候选卡数：min(3, 可用词数)。
int practiceCardCount(WordCategory category) =>
    math.min(3, practiceUsableWords(category).length);

/// 词库 + 类别 + 题型 → 回合池（规格 §5）。
///
/// - 只使用启用词；词序用 [rng] 洗牌（默认 `Random()`，测试可传固定种子）；
/// - 所有回合 `contentKey = 'practice'`；
/// - 可用词 < 2（或 cardCount < 1）返回空池（调用方已禁用入口，仍做防御）；
/// - 候选卡采样与展示顺序洗牌交给 SessionAssembler；[cardCount] 由调用方
///   按 [practiceCardCount] 计算并同时传给 `TrainingConfig`。
CourseRoundSet buildPracticeRounds({
  required WordCategory category,
  required PracticeTemplate template,
  required int cardCount,
  math.Random? rng,
}) {
  final random = rng ?? math.Random();
  final words = practiceUsableWords(category)..shuffle(random);
  final courseId = 'practice-${category.categoryId}-${template.id}';
  if (words.length < PracticeTemplate.minWords || cardCount < 1) {
    return CourseRoundSet(
      courseId: courseId,
      categoryId: category.categoryId,
      roundPool: const [],
    );
  }

  final rounds = switch (template) {
    PracticeTemplate.sayWord => _sayWordRounds(words),
    PracticeTemplate.listenTap || PracticeTemplate.tapSelect =>
      _choiceRounds(template, words),
    PracticeTemplate.dragDrop => _dragDropRounds(words),
  };
  return CourseRoundSet(
    courseId: courseId,
    categoryId: category.categoryId,
    roundPool: rounds,
  );
}

/// 认一认：每词一回合，单张正确卡；词音放 extra 供「给提示」播放。
List<TrainingRound> _sayWordRounds(List<Word> words) => [
      for (final word in words)
        TrainingRound.fromJson({
          'templateKey': PracticeTemplate.sayWord.id,
          'contentKey': practiceContentKey,
          'questionString': '这是什么？',
          // 题干音是通用问句；词音只在「给提示」时播（避免变成提示）。
          'questionAudio': AudioAssets.questionWhatIsThis,
          'questionCards': [
            {
              'label': word.name,
              'url': word.image,
              'isCorrect': true,
            },
          ],
          'answerString': word.name,
          'answerType': 'stringEqual',
          'wordId': word.wordId,
          'wordAudio': word.audio,
        }),
    ];

/// 听一听 / 找一找：每词一回合，候选 = 全部启用词，正确卡唯一。
List<TrainingRound> _choiceRounds(
  PracticeTemplate template,
  List<Word> words,
) =>
    [
      for (final word in words)
        TrainingRound.fromJson({
          'templateKey': template.id,
          'contentKey': practiceContentKey,
          'questionString': template == PracticeTemplate.tapSelect
              ? '哪个是${word.name}？'
              : '',
          // 题干音 = 该词词音（引擎进入回合时播放）。
          'questionAudio': word.audio,
          'questionCards': [
            for (final candidate in words)
              {
                'label': candidate.name,
                'url': candidate.image,
                'isCorrect': candidate.wordId == word.wordId,
              },
          ],
          'answerString': word.name,
          'answerType': 'stringEqual',
        }),
    ];

/// 拖一拖：按 3 词分组，余数 1 并入上一组（组大小 2～4），图图配对。
List<TrainingRound> _dragDropRounds(List<Word> words) {
  final groups = <List<Word>>[];
  for (var i = 0; i < words.length; i += 3) {
    groups.add(words.sublist(i, math.min(i + 3, words.length)));
  }
  if (groups.length >= 2 && groups.last.length == 1) {
    final last = groups.removeLast();
    groups.last.addAll(last);
  }
  return [
    for (final group in groups)
      TrainingRound.fromJson({
        'templateKey': PracticeTemplate.dragDrop.id,
        'contentKey': practiceContentKey,
        'questionString': practiceDragQuestion,
        'questionCards': [
          for (final word in group)
            {
              'label': word.name,
              'url': word.image,
              'isCorrect': true,
            },
        ],
        'destCards': [
          for (final word in group)
            {
              'label': word.name,
              'url': word.image,
              'isCorrect': true,
            },
        ],
        'answerType': 'region',
      }),
  ];
}
