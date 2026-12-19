import 'training_mode.dart';
import 'training_round.dart';

/// 一次训练会话（本地组装对象，非服务端下发对象）。
///
/// 原版语义：getroundres 下发回合数组，客户端按「教学模式=每内容一回合固定顺序、
/// 泛化模式=所选内容池随机洗牌」组装出本次会话的回合序列（SessionAssembler 负责）。
/// 计数器（roundCount/totalMistakes）由引擎状态持有，会话只存不可变配置。
class TrainingSession {
  const TrainingSession({
    required this.courseId,
    required this.categoryId,
    required this.mode,
    required this.rounds,
  });

  final String courseId;
  final String categoryId;
  final TrainingMode mode;
  final List<TrainingRound> rounds;

  int get maxRoundCount => rounds.length;

  bool get isEmpty => rounds.isEmpty;

  TrainingSession copyWith({List<TrainingRound>? rounds}) => TrainingSession(
        courseId: courseId,
        categoryId: categoryId,
        mode: mode,
        rounds: rounds ?? this.rounds,
      );
}
