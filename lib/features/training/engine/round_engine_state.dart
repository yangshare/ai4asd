import '../../../content/models/training_round.dart';
import '../../../content/models/training_session.dart';
import 'judging.dart';

/// 会话阶段（线性状态机：loading → setup → active → hint → … → finished）。
enum RoundPhase { sessionLoading, awaitingSetup, roundActive, hintRound, sessionFinished }

/// 引擎唯一权威状态源（单类 + phase 枚举，线性状态机不做深 sealed 层次）。
class RoundEngineState {
  const RoundEngineState({
    this.phase = RoundPhase.sessionLoading,
    this.session,
    this.roundIndex = 0,
    this.answerLocked = false,
    this.wrongAttemptsInRound = 0,
    this.hintVisible = false,
    this.lastVerdict,
    this.totalMistakes = 0,
    this.lightFeedback = false,
  });

  final RoundPhase phase;
  final TrainingSession? session;
  final int roundIndex;

  /// 答题锁：判定/反馈窗口期间为 true（对应原版 enableAnswer 取反）。
  final bool answerLocked;

  /// 本回合答错次数（答错不清零、不结束回合，重试直到对）。
  final int wrongAttemptsInRound;

  /// autoHint 高亮（无应答/答错 2 次后触发）。
  final bool hintVisible;

  /// 最近一次判定结论（驱动 UI 反馈动画/音效挂钩）。
  final VerdictKind? lastVerdict;

  /// 累计错误数（本地统计，无上报——原版无成绩上报端点）。
  final int totalMistakes;

  /// 轻反馈模式（今日计划内的屏幕任务）：答对后播表扬音 + 星星，
  /// 不弹「继续学习 / 更换内容」鼓励页，自动进入下一题。
  final bool lightFeedback;

  TrainingRound? get currentRound {
    final s = session;
    if (s == null || roundIndex >= s.rounds.length) return null;
    return s.rounds[roundIndex];
  }

  bool get hasMoreRounds =>
      session != null && roundIndex + 1 < session!.rounds.length;

  RoundEngineState copyWith({
    RoundPhase? phase,
    TrainingSession? session,
    int? roundIndex,
    bool? answerLocked,
    int? wrongAttemptsInRound,
    bool? hintVisible,
    VerdictKind? lastVerdict,
    bool clearVerdict = false,
    int? totalMistakes,
    bool? lightFeedback,
  }) {
    return RoundEngineState(
      phase: phase ?? this.phase,
      session: session ?? this.session,
      roundIndex: roundIndex ?? this.roundIndex,
      answerLocked: answerLocked ?? this.answerLocked,
      wrongAttemptsInRound: wrongAttemptsInRound ?? this.wrongAttemptsInRound,
      hintVisible: hintVisible ?? this.hintVisible,
      lastVerdict: clearVerdict ? null : (lastVerdict ?? this.lastVerdict),
      totalMistakes: totalMistakes ?? this.totalMistakes,
      lightFeedback: lightFeedback ?? this.lightFeedback,
    );
  }
}
