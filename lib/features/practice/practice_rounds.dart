import 'dart:math' as math;

import '../../content/models/course_round_set.dart';
import '../../content/models/training_mode.dart';
import '../../content/models/training_round.dart';
import '../../content/models/word.dart';
import '../../core/audio/audio_assets.dart';
import 'practice_template.dart';

/// 泛化 / 教学的会话题数（认一认 / 听一听 / 找一找）。
const int practiceMaxRounds = 10;

/// 拖一拖每回合卡数（固定 3 词一组，余 1 并入上一组）。
const int practiceDragGroupSize = 3;

/// 拖拽回合题干（图图配对，不要求识字）。
const String practiceDragQuestion = '把图片拖到一样的位置';

/// 类别内可用词（已应用停用词覆盖后 `!disabled` 的词）。
List<Word> practiceUsableWords(WordCategory category) =>
    category.words.where((w) => !w.disabled).toList();

/// 词库 + 类别 + 所选词 + 模式 → 回合池（规格 §6）。
///
/// - 回合 `contentKey = word.wordId`（教学 / 泛化过滤键）；
/// - 认一认 / 听一听 / 找一找：泛化 = 所选词洗牌循环取满 10 题，教学 = 所选词 × 10；
/// - 拖一拖：3 词一组（余 1 并入上一组），contentKey = 组首词 wordId；
/// - 防御不满足（空选择 / 泛化 <2 / 教学 ≠1 / 非拖拽 cardCount < 2）返回空池。
CourseRoundSet buildPracticeRounds({
  required WordCategory category,
  required PracticeTemplate template,
  required List<String> selectedWordIds,
  required TrainingMode mode,
  int cardCount = 3,
  math.Random? rng,
}) {
  final random = rng ?? math.Random();
  final usable = practiceUsableWords(category);
  final selectedSet = selectedWordIds.toSet();
  final words = [for (final w in usable) if (selectedSet.contains(w.wordId)) w];
  final courseId = 'practice-${category.categoryId}-${template.id}';
  CourseRoundSet empty() => CourseRoundSet(
        courseId: courseId,
        categoryId: category.categoryId,
        roundPool: const [],
      );

  if (words.isEmpty) return empty();
  if (mode == TrainingMode.general) {
    if (words.length < 2) return empty();
  } else if (words.length != 1) {
    return empty();
  }
  if (template != PracticeTemplate.dragDrop && cardCount < 2) return empty();

  if (template == PracticeTemplate.dragDrop) {
    final ordered = mode == TrainingMode.general ? ([...words]..shuffle(random)) : words;
    return CourseRoundSet(
      courseId: courseId,
      categoryId: category.categoryId,
      roundPool: _dragDropRounds(ordered, random),
    );
  }

  final List<Word> sequence;
  if (mode == TrainingMode.general) {
    final shuffled = [...words]..shuffle(random);
    sequence = [
      for (var i = 0; i < practiceMaxRounds; i++) shuffled[i % shuffled.length],
    ];
  } else {
    sequence = List<Word>.filled(practiceMaxRounds, words.single);
  }
  final confusable = _confusableIds(usable);
  return CourseRoundSet(
    courseId: courseId,
    categoryId: category.categoryId,
    roundPool: [
      for (final word in sequence)
        template == PracticeTemplate.sayWord
            ? _sayWordRound(word)
            : _choiceRound(template, word, usable, confusable),
    ],
  );
}

/// 易混词双向映射：任一方声明 `confusables`，双方在选择候选卡中互斥。
Map<String, Set<String>> _confusableIds(List<Word> words) {
  final map = <String, Set<String>>{};
  for (final word in words) {
    for (final other in word.confusables) {
      if (other.isEmpty || other == word.wordId) continue;
      map.putIfAbsent(word.wordId, () => <String>{}).add(other);
      map.putIfAbsent(other, () => <String>{}).add(word.wordId);
    }
  }
  return map;
}

TrainingRound _sayWordRound(Word word) => TrainingRound.fromJson({
      'templateKey': PracticeTemplate.sayWord.id,
      'contentKey': word.wordId,
      'questionString': '这是什么？',
      'questionAudio': AudioAssets.questionWhatIsThis,
      'questionCards': [
        {'label': word.name, 'url': word.image, 'isCorrect': true},
      ],
      'answerString': word.name,
      'answerType': 'stringEqual',
      'wordId': word.wordId,
      'wordAudio': word.audio,
    });

TrainingRound _choiceRound(
  PracticeTemplate template,
  Word word,
  List<Word> usable,
  Map<String, Set<String>> confusable,
) {
  final excluded = confusable[word.wordId] ?? const <String>{};
  return TrainingRound.fromJson({
    'templateKey': template.id,
    'contentKey': word.wordId,
    'questionString':
        template == PracticeTemplate.tapSelect ? '哪个是${word.name}？' : '',
    'questionAudio': word.audio,
    'questionCards': [
      for (final candidate in usable)
        if (candidate.wordId == word.wordId ||
            !excluded.contains(candidate.wordId))
          {
            'label': candidate.name,
            'url': candidate.image,
            'isCorrect': candidate.wordId == word.wordId,
          },
    ],
    'answerString': word.name,
    'answerType': 'stringEqual',
  });
}

List<TrainingRound> _dragDropRounds(List<Word> words, math.Random random) {
  final groups = <List<Word>>[];
  for (var i = 0; i < words.length; i += practiceDragGroupSize) {
    groups.add(words.sublist(i, math.min(i + practiceDragGroupSize, words.length)));
  }
  if (groups.length >= 2 && groups.last.length == 1) {
    final last = groups.removeLast();
    groups.last.addAll(last);
  }
  return [
    for (final group in groups)
      TrainingRound.fromJson({
        'templateKey': PracticeTemplate.dragDrop.id,
        'contentKey': group.first.wordId,
        'questionString': practiceDragQuestion,
        'questionCards': [
          for (final word in ([...group]..shuffle(random)))
            {'label': word.name, 'url': word.image, 'isCorrect': true},
        ],
        'destCards': [
          for (final word in group)
            {'label': word.name, 'url': word.image, 'isCorrect': true},
        ],
        'answerType': 'region',
      }),
  ];
}
