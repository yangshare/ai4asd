import 'dart:math' as math;

import '../../content/models/word.dart';
import '../audio/audio_assets.dart';
import '../record/mastery_evaluator.dart';

/// 一条听指令题目（规格 §6.1/§6.2）：目标词、候选卡（含正确项）、
/// 步数、给家长看的题干与题干音。
class InstructionSpec {
  const InstructionSpec({
    required this.word,
    required this.cards,
    required this.steps,
    required this.question,
    required this.audio,
  });

  /// 目标词。
  final Word word;

  /// 展示顺序的候选卡：正确词 + 干扰词（最多 2 个）。
  final List<Word> cards;

  /// 1 一步 / 2 两步。
  final int steps;

  /// 给家长看的题干文本。
  final String question;

  /// 进回合自动播的指令音。
  final String audio;
}

/// 听指令出题（纯函数，规格 §6.1）。
///
/// [targets] 为空：按当日规则选目标——优先「不在认一认列表里」的已掌握词，
/// 再用学习中词补，最后允许与认一认重叠；每组内部按「日期 + wordId」定序，
/// 同日重进不变化。
/// [targets] 非空：按给定目标顺序出题（页面按已存计划出题用，续做不漂移）。
///
/// 干扰项取自听指令词池（已掌握 + 学习中、未停用、带图卡），优先不同类别；
/// 卡片顺序与干扰项都由「日期 + 目标词 id」确定性生成。
List<InstructionSpec> buildInstructionSpecs({
  required String day,
  required int steps,
  required WordBank bank,
  required Map<String, WordStatus> wordStatus,
  required List<String> sayWordIds,
  List<String>? targets,
  int count = 5,
}) {
  final pool = bank.words
      .where((w) =>
          !w.disabled &&
          (wordStatus[w.wordId] == WordStatus.mastered ||
              wordStatus[w.wordId] == WordStatus.learning))
      .toList();
  if (pool.isEmpty) return const [];

  final targetWords = targets != null
      ? _wordsOfIds(bank, targets)
      : _pickTargets(
          day: day,
          pool: pool,
          wordStatus: wordStatus,
          sayWordIds: sayWordIds,
          count: count,
        );

  return [
    for (final word in targetWords)
      _specFor(day: day, word: word, steps: steps, pool: pool),
  ];
}

List<Word> _wordsOfIds(WordBank bank, List<String> ids) {
  final result = <Word>[];
  for (final id in ids) {
    final word = bank.byId(id);
    if (word != null && !word.disabled) result.add(word);
  }
  return result;
}

/// 选目标：已掌握（非认一认）→ 学习中（非认一认）→ 已掌握 → 学习中。
List<Word> _pickTargets({
  required String day,
  required List<Word> pool,
  required Map<String, WordStatus> wordStatus,
  required List<String> sayWordIds,
  required int count,
}) {
  final saySet = sayWordIds.toSet();
  final mastered = pool
      .where((w) => wordStatus[w.wordId] == WordStatus.mastered)
      .toList();
  final learning = pool
      .where((w) => wordStatus[w.wordId] == WordStatus.learning)
      .toList();

  final ordered = <Word>[];
  final used = <String>{};

  void take(List<Word> source, bool Function(Word) where) {
    final candidates = source
        .where((w) => !used.contains(w.wordId) && where(w))
        .toList()
      ..sort((a, b) => _seed('$day:${a.wordId}')
          .compareTo(_seed('$day:${b.wordId}')));
    for (final w in candidates) {
      if (ordered.length >= count) break;
      ordered.add(w);
      used.add(w.wordId);
    }
  }

  take(mastered, (w) => !saySet.contains(w.wordId));
  take(learning, (w) => !saySet.contains(w.wordId));
  take(mastered, (_) => true);
  take(learning, (_) => true);
  return ordered;
}

InstructionSpec _specFor({
  required String day,
  required Word word,
  required int steps,
  required List<Word> pool,
}) {
  final distractors = _pickDistractors(
    pool,
    word,
    math.Random(_seed('$day:${word.wordId}:cards')),
  );
  final cards = [word, ...distractors]
    ..shuffle(math.Random(_seed('$day:${word.wordId}:order')));
  return InstructionSpec(
    word: word,
    cards: cards,
    steps: steps,
    question: steps == 2 ? '先拿${word.name}，再给妈妈' : '把${word.name}给妈妈',
    audio: AudioAssets.instruction(word.wordId, steps),
  );
}

/// 干扰项：优先异类、其次同类，最多 2 个；只取带图卡的词。
List<Word> _pickDistractors(List<Word> pool, Word target, math.Random random) {
  final candidates = pool
      .where((w) =>
          w.wordId != target.wordId &&
          w.image != null &&
          w.image!.isNotEmpty)
      .toList()
    ..shuffle(random);
  final different =
      candidates.where((w) => w.categoryId != target.categoryId);
  final same = candidates.where((w) => w.categoryId == target.categoryId);
  return [...different, ...same].take(2).toList();
}

/// FNV-1a 32 位：跨进程稳定的确定性种子
///（`String.hashCode` 不承诺跨运行一致，不能用）。
int _seed(String text) {
  var hash = 0x811C9DC5;
  for (final unit in text.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  return hash;
}
