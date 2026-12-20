import '../../content/models/course_round_set.dart';
import '../../content/models/practice_course.dart';
import '../../content/models/training_mode.dart';
import '../../content/models/training_round.dart';
import '../training/engine/session_assembler.dart';

/// 逻辑课题池 → CourseRoundSet（categoryId = courseId；roundPool = 题目原样）。
CourseRoundSet buildLogicRounds({
  required String courseId,
  required List<TrainingRound> rounds,
}) =>
    CourseRoundSet(
      courseId: 'practice-logic-$courseId',
      categoryId: courseId,
      roundPool: List.unmodifiable(rounds),
    );

/// 按子内容的 roundKeys 过滤题池，保持原顺序。
List<TrainingRound> logicRoundsForContent(
  List<TrainingRound> rounds,
  LogicContent content,
) {
  final keys = content.roundKeys.toSet();
  return [for (final r in rounds) if (keys.contains(r.contentKey)) r];
}

/// 按 id 查找子内容；[id] 为 null 或未命中返回 null。
LogicContent? logicContentById(List<LogicContent> contents, String? id) {
  if (id == null) return null;
  for (final c in contents) {
    if (c.id == id) return c;
  }
  return null;
}

/// 逻辑会话 TrainingConfig：general、selectedContents = 传入回合的全部
/// contentKey、cardCount 默认 3；允许单题子内容（allowSingleContent）。
TrainingConfig logicTrainingConfig({
  required String courseId,
  required List<TrainingRound> rounds,
  int cardCount = 3,
}) =>
    TrainingConfig(
      courseId: 'practice-logic-$courseId',
      categoryId: courseId,
      mode: TrainingMode.general,
      selectedContents: [for (final r in rounds) r.contentKey],
      cardCount: cardCount,
      allowSingleContent: true,
    );
