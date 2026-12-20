import '../../content/models/course_round_set.dart';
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

/// 逻辑会话 TrainingConfig：general、selectedContents = 全部 contentKey、
/// cardCount 默认 3。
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
    );
