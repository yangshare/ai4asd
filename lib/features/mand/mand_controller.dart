import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/clock.dart';
import '../../core/plan/plan_models.dart';
import '../../core/record/mand_round_log.dart';
import '../../core/record/practice_event.dart';
import '../../core/record/record_store.dart';
import '../../core/speech/prompt_level.dart';
import '../today/today_controller.dart';
import '../today/today_hints.dart';

/// 要哪个任务的阶段（规格 §5.2）：
/// setup（选强化物）→ waiting（5 秒等待）→ prompted（5 秒后给提示建议）
/// → feedback（马上给他 / 下一轮）→ … → finished。
enum MandPhase { setup, waiting, prompted, feedback, finished }

/// 提要求任务的运行时状态（页面只读）。
class MandState {
  const MandState({
    this.phase = MandPhase.setup,
    this.roundTarget = 8,
    this.secondsLeft = 5,
    this.selectedReinforcers = const [],
    this.log = const [],
    this.currentReinforcerId,
    this.message,
    this.skipped = false,
  });

  final MandPhase phase;
  final int roundTarget;
  final int secondsLeft;
  final List<String> selectedReinforcers;
  final List<MandRoundLog> log;
  final String? currentReinforcerId;
  final String? message;
  final bool skipped;

  int get completedRounds => log.length;

  /// 当前轮次（1 基）。feedback 阶段本轮已写入 log，不能再 +1，
  /// 否则末轮会显示成第 9/8 轮。
  int get currentRoundNumber =>
      phase == MandPhase.feedback ? completedRounds : completedRounds + 1;

  int get pCount => log.where((e) => e.level == PromptLevel.p).length;
  int get eCount => log.where((e) => e.level == PromptLevel.e).length;
  int get fCount => log.where((e) => e.level == PromptLevel.f).length;

  MandState copyWith({
    MandPhase? phase,
    int? roundTarget,
    int? secondsLeft,
    List<String>? selectedReinforcers,
    List<MandRoundLog>? log,
    String? currentReinforcerId,
    String? message,
    bool clearMessage = false,
    bool? skipped,
  }) => MandState(
    phase: phase ?? this.phase,
    roundTarget: roundTarget ?? this.roundTarget,
    secondsLeft: secondsLeft ?? this.secondsLeft,
    selectedReinforcers: selectedReinforcers ?? this.selectedReinforcers,
    log: log ?? this.log,
    currentReinforcerId: currentReinforcerId ?? this.currentReinforcerId,
    message: clearMessage ? null : (message ?? this.message),
    skipped: skipped ?? this.skipped,
  );
}

/// 要哪个：5 秒等待 + 8 轮或 5 分钟结束（规格 §5.2）。
///
/// 家长把强化物放在看得见够不着的地方，App 只负责等待计时、提示建议与
/// 轮次记录；每轮都按计划顺序轮换强化物，事件立即落盘、退出可续做。
///
/// 会话窗口口径：**每次进入页面重新起算 5 分钟**（续做不累计）——规格的
/// 5 分钟针对单次陪伴任务；会话级计时器在 waiting/prompted 期间也生效，
/// 家长停在提示不判定时到点即结束，不会无限延长。
class MandController extends Notifier<MandState> {
  Timer? _ticker;
  Timer? _feedbackTimer;
  Timer? _sessionTimer;
  DateTime _startedAt = DateTime.now();
  DateTime _roundStartedAt = DateTime.now();

  static const Duration roundWindow = Duration(seconds: 5);
  static const Duration sessionWindow = Duration(minutes: 5);
  static const Duration feedbackWindow = Duration(milliseconds: 1500);

  @override
  MandState build() {
    ref.onDispose(_cleanup);
    return const MandState();
  }

  /// 进入页面时调用：有历史日志 → 直接续做；否则停在选强化物。
  ///
  /// 无条件重置：同一 Notifier 实例被再次进入时也能从持久化日志恢复，
  /// 并取消上一会话遗留的计时器。
  void start({
    required List<String> selected,
    required List<MandRoundLog> log,
    required int roundTarget,
  }) {
    _cleanup();
    _startedAt = ref.read(nowProvider)();
    state = MandState(
      phase: MandPhase.setup,
      roundTarget: roundTarget,
      selectedReinforcers: selected,
      log: log,
    );
    if (log.isNotEmpty) {
      _beginSession();
      _beginRound();
    }
  }

  void toggleReinforcer(String id) {
    if (state.phase != MandPhase.setup) return;
    final list = [...state.selectedReinforcers];
    if (list.contains(id)) {
      list.remove(id);
    } else {
      if (list.length >= 3) return;
      list.add(id);
    }
    state = state.copyWith(selectedReinforcers: list);
  }

  void confirmSetup() {
    if (state.phase != MandPhase.setup) return;
    if (state.selectedReinforcers.length < 2) return;
    unawaited(
      ref
          .read(todayProvider.notifier)
          .setMandReinforcers(state.selectedReinforcers),
    );
    _beginSession();
    _beginRound();
  }

  /// 武装会话级 5 分钟计时器（每次进入/开始会话重新起算）。
  void _beginSession() {
    _startedAt = ref.read(nowProvider)();
    _sessionTimer?.cancel();
    _sessionTimer = Timer(sessionWindow, _finish);
  }

  /// 家长判定本轮：P 主动说出 / E 提示后说出 / F 没说（下一轮再试）。
  void judge(PromptLevel level) {
    if (state.phase != MandPhase.waiting && state.phase != MandPhase.prompted) {
      return;
    }
    _ticker?.cancel();
    final now = DateTime.now();
    final log = MandRoundLog(
      level: level,
      reinforcerId: state.currentReinforcerId,
      ts: now.toIso8601String(),
    );
    final nextLog = [...state.log, log];
    state = state.copyWith(
      phase: MandPhase.feedback,
      log: nextLog,
      message: level == PromptLevel.f ? '没关系，下一轮再试' : '马上给他！',
    );

    final day = ref.read(todayProvider).value?.day ?? '';
    final appendFuture = ref
        .read(recordStoreProvider)
        .append(
          PracticeEvent(
            ts: now.toIso8601String(),
            day: day,
            taskType: TaskType.mand.name,
            targetId: log.reinforcerId ?? '',
            promptLevel: level,
            attempts: 1,
            durationMs: now.difference(_roundStartedAt).inMilliseconds,
            reinforcerId: log.reinforcerId,
          ),
        );
    final recordFuture = ref
        .read(todayProvider.notifier)
        .recordMandRound(nextLog, state.selectedReinforcers);
    // 饱和提示的数据源是落盘事件：状态更新会立即触发重算，但 append 还在
    // 异步队列里；等两个写入都完成后主动再算一次，避免「连续 3 天」当次丢失。
    unawaited(_invalidateHintsAfter(appendFuture, recordFuture));

    _feedbackTimer?.cancel();
    _feedbackTimer = Timer(feedbackWindow, () {
      if (state.completedRounds >= state.roundTarget) {
        _finish();
      } else {
        _beginRound();
      }
    });
  }

  /// 跳过顺延：当天不做，不计失败。
  void skip() {
    _cleanup();
    unawaited(ref.read(todayProvider.notifier).skipMand());
    state = state.copyWith(phase: MandPhase.finished, skipped: true);
  }

  /// 离开页面：只停计时器，不标记完成（中途退出不得在后台被计时器结算）。
  ///
  /// 幂等：已完成/已跳过时调用同样无害（计时器此时已为 null）。
  void abortSession() => _cleanup();

  void _beginRound() {
    if (state.completedRounds >= state.roundTarget) {
      _finish();
      return;
    }
    // 轮次边界的二次守卫；会话计时器负责 waiting/prompted 期间按时结束。
    if (ref.read(nowProvider)().difference(_startedAt) >= sessionWindow) {
      _finish();
      return;
    }
    if (state.selectedReinforcers.isEmpty) {
      state = state.copyWith(phase: MandPhase.setup);
      return;
    }
    _roundStartedAt = DateTime.now();
    state = state.copyWith(
      phase: MandPhase.waiting,
      secondsLeft: roundWindow.inSeconds,
      currentReinforcerId:
          state.selectedReinforcers[state.completedRounds %
              state.selectedReinforcers.length],
      clearMessage: true,
    );
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (state.phase != MandPhase.waiting) return;
      final left = state.secondsLeft - 1;
      if (left <= 0) {
        _ticker?.cancel();
        state = state.copyWith(phase: MandPhase.prompted, secondsLeft: 0);
      } else {
        state = state.copyWith(secondsLeft: left);
      }
    });
  }

  void _finish() {
    // 幂等：会话计时器与轮次边界可能先后触发，结算只做一次。
    if (state.phase == MandPhase.finished) return;
    _ticker?.cancel();
    _feedbackTimer?.cancel();
    _sessionTimer?.cancel();
    _sessionTimer = null;
    unawaited(ref.read(todayProvider.notifier).completeMand());
    state = state.copyWith(phase: MandPhase.finished);
  }

  /// 等事件落盘与今日状态写入都结束后，再重算一次今日提示。
  Future<void> _invalidateHintsAfter(
    Future<void> appendFuture,
    Future<void> recordFuture,
  ) async {
    try {
      await Future.wait([appendFuture, recordFuture], eagerError: false);
    } catch (_) {
      // 写入失败不打断提要求流程；提示仍重算一次（读到的是已落盘部分）。
    } finally {
      try {
        ref.invalidate(todayHintsProvider);
      } catch (_) {
        // 页面已销毁时无需刷新。
      }
    }
  }

  void _cleanup() {
    _ticker?.cancel();
    _feedbackTimer?.cancel();
    _sessionTimer?.cancel();
    _ticker = null;
    _feedbackTimer = null;
    _sessionTimer = null;
  }
}

final mandProvider = NotifierProvider<MandController, MandState>(
  MandController.new,
);
