import '../../content/models/word.dart';
import '../speech/prompt_level.dart';
import 'practice_event.dart';

/// 词掌握状态（由记录推导，不手动维护，规格 §6）。
enum WordStatus {
  unlearned('未学'),
  learning('学习中'),
  mastered('已掌握');

  const WordStatus(this.label);
  final String label;
}

/// 掌握判定（纯函数）：
/// - 连续 2 次 P → 已掌握；
/// - 已掌握后连续 2 次 E/F → 回退学习中；
/// - 只有 1 次记录不判掌握；跳过（F）计入连续计数；
/// - 首次使用勾选的「已会词」以已掌握为初值参与回退（[seeded]）。
class MasteryEvaluator {
  MasteryEvaluator._();

  static WordStatus evaluate(
    String wordId,
    List<PracticeEvent> events, {
    bool seeded = false,
  }) {
    final relevant = events
        .where((e) => e.taskType == 'say' && e.targetId == wordId)
        .toList()
      ..sort((a, b) => _epoch(a.ts).compareTo(_epoch(b.ts)));
    if (relevant.isEmpty) {
      return seeded ? WordStatus.mastered : WordStatus.unlearned;
    }
    var status = seeded ? WordStatus.mastered : WordStatus.learning;
    var pStreak = 0;
    var failStreak = 0;
    for (final e in relevant) {
      if (e.promptLevel == PromptLevel.p) {
        pStreak++;
        failStreak = 0;
        if (status != WordStatus.mastered && pStreak >= 2) {
          status = WordStatus.mastered;
        }
      } else {
        pStreak = 0;
        failStreak++;
        if (status == WordStatus.mastered && failStreak >= 2) {
          status = WordStatus.learning;
        }
      }
    }
    return status;
  }

  static Map<String, WordStatus> evaluateAll(
    List<Word> words,
    List<PracticeEvent> events,
    Set<String> seededWordIds,
  ) {
    return {
      for (final w in words)
        w.wordId: evaluate(
          w.wordId,
          events,
          seeded: seededWordIds.contains(w.wordId),
        ),
    };
  }

  static int _epoch(String ts) =>
      DateTime.tryParse(ts)?.microsecondsSinceEpoch ?? 0;
}
