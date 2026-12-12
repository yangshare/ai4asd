import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../content/content_repository.dart';
import '../../../core/audio/audio_assets.dart';
import '../../../core/audio/audio_service.dart';
import '../../settings/settings_controller.dart';
import 'answer_guard.dart';
import 'answer_payload.dart';
import 'judging.dart';
import 'round_callbacks.dart' show RoundEngineApi;
import 'round_engine_state.dart';
import 'session_assembler.dart';

/// 回合引擎状态机（对应原版 GameRound 体系：GameRoundStart → 出题 →
/// 交互 → GameRoundCheck → 反馈 → UIHintRound → GameRoundNext → finishClock）。
///
/// 行为规格（全部还原自情报 05）：
/// - 答错只累计 mistakes，**不结束回合、不清进度**，直到选对；
/// - 2 秒防抖锁（AnswerGuard），窗口内提交 → toast「不要点太快哦，请稍等2秒！」；
/// - 答对反馈 = 正确音 + praiseAudios 随机表扬 + 掌声叠加，随后弹 UIHintRound；
/// - 无应答超时 / 答错 ≥2 次 → autoHint 高亮正确卡；
/// - 每回合答对后必弹 UIHintRound（继续学习/更换内容）；
/// - 无成绩上报，totalMistakes 仅本地统计。
///
/// Notifier（Riverpod 3.x，autoDispose 默认）：退出课程即销毁，
/// 等价原版回合切换 removeAllDragNode 清场语义。
/// 注意：Dart 3.14 起隐式接口实现不再成立，须显式 implements RoundEngineApi。
class RoundEngine extends Notifier<RoundEngineState>
    implements RoundEngineApi {
  AnswerGuard? _guard;
  AudioService? _audio;
  CourseRoundSet? _pool;
  TrainingConfig? _config;
  void Function(String message)? _toast;
  bool _autoHintEnabled = true;
  Timer? _noAnswerTimer;
  Timer? _feedbackTimer;
  bool _lightFeedback = false;
  Timer? _lightTimer;
  bool _disposed = false;
  final math.Random _rng = math.Random();

  static const Duration feedbackWindow = Duration(milliseconds: 900);
  static const Duration wrongFeedbackWindow = Duration(milliseconds: 700);
  static const Duration noAnswerTimeout = Duration(seconds: 8);
  static const Duration lightFeedbackWindow = Duration(milliseconds: 1200);

  @override
  RoundEngineState build() {
    ref.onDispose(_cleanup);
    return const RoundEngineState();
  }

  /// 进入课程：加载完成的回合池 + 配置。
  /// [settingSaved] = 重进课程已有上次设置（中断恢复，跳过设置面板）。
  /// [lightFeedback] = 轻反馈模式（今日计划内的屏幕任务）。
  void start({
    required CourseRoundSet pool,
    required TrainingConfig config,
    required bool settingSaved,
    bool lightFeedback = false,
    void Function(String message)? toast,
  }) {
    _disposed = false; // 同一实例被再次 start（重新进入任务）时复用。
    _pool = pool;
    _config = config;
    _toast = toast;
    _lightFeedback = lightFeedback;
    _audio = ref.read(audioServiceProvider);
    _autoHintEnabled = ref.read(settingsProvider).autoHint;
    _guard = AnswerGuard();
    state = state.copyWith(
      phase: RoundPhase.awaitingSetup,
      lightFeedback: lightFeedback,
    );
    if (settingSaved) {
      _beginSession();
    }
  }

  /// 防抖锁访问器（TrainingScaffold 组装 RoundTemplateArgs 用）。
  AnswerGuard? get guardOrNull => _guard;

  /// 设置面板「开始」：面板负责持久化 progress.* 键族，引擎只管开跑。
  void confirmSetup(TrainingConfig config) {
    _config = config;
    _autoHintEnabled = ref.read(settingsProvider).autoHint;
    _beginSession();
  }

  void _beginSession() {
    final pool = _pool;
    final config = _config;
    if (pool == null || config == null) return;
    try {
      final session = SessionAssembler.assemble(
          pool: pool, config: config, rng: _rng);
      state = state.copyWith(
        session: session,
        phase: RoundPhase.roundActive,
        roundIndex: 0,
        answerLocked: false,
        hintVisible: false,
        totalMistakes: 0,
        clearVerdict: true,
      );
      _enterRound(0);
    } on SessionConfigException catch (e) {
      // 校验文案：请选择一个哦！/ 最少选择两个哦！
      _toast?.call(e.message);
      state = state.copyWith(phase: RoundPhase.awaitingSetup);
    }
  }

  /// 今日计划内的轻反馈：每 [lightRewardEvery] 回合给一次星星动画。
  static const int lightRewardEvery = 6;

  bool _isRewardRound(int roundIndex) =>
      (roundIndex + 1) % lightRewardEvery == 0;

  /// 从当前回合直接推进（不经过 hintRound，不播奖励）。
  void _advanceFromActive() {
    final next = state.roundIndex + 1;
    if (state.hasMoreRounds) {
      _enterRound(next);
    } else {
      state = state.copyWith(
        phase: RoundPhase.sessionFinished,
        answerLocked: false,
        clearVerdict: true,
      );
    }
  }

  void _enterRound(int index) {
    if (_disposed) return;
    _guard?.reset();
    _cancelNoAnswerTimer();
    state = state.copyWith(
      roundIndex: index,
      phase: RoundPhase.roundActive,
      answerLocked: false,
      wrongAttemptsInRound: 0,
      hintVisible: false,
      clearVerdict: true,
    );
    _playQuestionAudio();
    _armNoAnswerTimer();
  }

  void _playQuestionAudio() {
    final round = state.currentRound;
    if (round == null) return;
    final audios = round.questionAudios.isNotEmpty
        ? round.questionAudios
        : [
            if (round.categoryAudio != null) round.categoryAudio!,
            if (round.describeAudio != null) round.describeAudio!,
          ];
    _audio?.playQuestion(audios);
  }

  /// 统一判定入口（模板经 RoundEngineApi 调用）。
  @override
  void submitAnswer(AnswerPayload payload) {
    if (_disposed) return;
    final s = state;
    if (s.phase != RoundPhase.roundActive || s.answerLocked) return;
    final guard = _guard;
    final round = s.currentRound;
    if (guard == null || round == null) return;

    // 2 秒防抖：窗口内提交拒绝 + 提示（防儿童连点误判）。
    if (!guard.tryAcquire()) {
      _toast?.call('不要点太快哦，请稍等2秒！');
      return;
    }

    _cancelNoAnswerTimer();
    state = state.copyWith(answerLocked: true);

    final verdict = judgeRound(round, payload);
    if (verdict.kind == VerdictKind.skipped) {
      // F：不罚、不纠缠，直接下一题（认一认的「没说」档）。
      _feedbackTimer?.cancel();
      _lightTimer?.cancel();
      _advanceFromActive();
      return;
    }
    if (verdict.kind == VerdictKind.correct) {
      // 答对：正确音 + 随机表扬 + 掌声叠加。
      _audio?.playCorrect(round.answerYAudio ?? AudioAssets.correct);
      _audio?.playPraise(AudioAssets.praise);
      _audio?.playApplause(AudioAssets.applause);
      state = state.copyWith(lastVerdict: VerdictKind.correct);
      _feedbackTimer = Timer(feedbackWindow, () {
        if (_disposed) return;
        if (_lightFeedback && !_isRewardRound(state.roundIndex)) {
          // 反馈要轻（规格 §5.4）：音效已播，立刻下一题，不弹任何东西。
          state = state.copyWith(answerLocked: false);
          _advanceFromActive();
          return;
        }
        state = state.copyWith(
            phase: RoundPhase.hintRound, answerLocked: false);
        if (_lightFeedback) {
          // 每 6 回合一次星星奖励动画，随后自动继续。
          _lightTimer = Timer(lightFeedbackWindow, () {
            if (!_disposed) continueToNext();
          });
        }
      });
    } else {
      // 答错：累计错误、不清进度、不结束回合，短反馈后解锁继续。
      _audio?.playIncorrect(round.answerNAudio ?? AudioAssets.incorrect);
      state = state.copyWith(
        lastVerdict: VerdictKind.incorrect,
        wrongAttemptsInRound: s.wrongAttemptsInRound + 1,
        totalMistakes: s.totalMistakes + 1,
      );
      _feedbackTimer = Timer(wrongFeedbackWindow, () {
        if (_disposed) return;
        state = state.copyWith(answerLocked: false, clearVerdict: true);
        _armNoAnswerTimer();
      });
      // 答错 ≥2 次：autoHint 高亮正确卡（原版触发条件未还原，此为可配兜底）。
      if (_autoHintEnabled && s.wrongAttemptsInRound + 1 >= 2) {
        state = state.copyWith(hintVisible: true);
      }
    }
  }

  /// 无应答超时 / 手动请求提示（autoHint）。
  @override
  void requestHint() {
    if (_disposed) return;
    if (state.phase == RoundPhase.roundActive) {
      state = state.copyWith(hintVisible: true);
    }
  }

  /// UIHintRound「继续学习」→ GameRoundNext。
  void continueToNext() {
    _lightTimer?.cancel();
    _lightTimer = null;
    if (_disposed || state.phase != RoundPhase.hintRound) return;
    final next = state.roundIndex + 1;
    if (state.hasMoreRounds) {
      _enterRound(next);
    } else {
      state = state.copyWith(phase: RoundPhase.sessionFinished);
    }
  }

  /// UIHintRound「更换内容」→ 重开设置面板。
  void reopenSetup() {
    if (_disposed) return;
    _cancelNoAnswerTimer();
    state = state.copyWith(phase: RoundPhase.awaitingSetup);
  }

  /// 退出课程（停音 + 清计时器；Notifier dispose 兜底）。
  void exitSession() {
    _audio?.stopQuestion();
    _cleanup();
  }

  // ---- 内部 ----

  void _armNoAnswerTimer() {
    _noAnswerTimer?.cancel();
    _noAnswerTimer = Timer(noAnswerTimeout, () {
      if (!_disposed && state.phase == RoundPhase.roundActive) {
        state = state.copyWith(hintVisible: true);
      }
    });
  }

  void _cancelNoAnswerTimer() {
    _noAnswerTimer?.cancel();
    _noAnswerTimer = null;
  }

  void _cleanup() {
    _disposed = true;
    _noAnswerTimer?.cancel();
    _feedbackTimer?.cancel();
    _lightTimer?.cancel();
    _noAnswerTimer = null;
    _feedbackTimer = null;
    _lightTimer = null;
    _audio?.stopQuestion();
  }
}

final roundEngineProvider =
    NotifierProvider<RoundEngine, RoundEngineState>(RoundEngine.new);
