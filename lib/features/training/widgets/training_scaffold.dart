import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../content/models/training_mode.dart';
import '../../../content/models/training_round.dart';
import '../../../core/ui/app_button.dart';
import '../engine/answer_guard.dart';
import '../engine/round_callbacks.dart';
import '../engine/round_engine.dart';
import '../engine/round_engine_state.dart';
import '../engine/judging.dart';
import '../engine/template_registry.dart';
import '../setting_panel.dart';
import 'hint_round_overlay.dart';
import 'light_feedback_overlay.dart';

/// 训练壳（对应原版 GxxScene 的训练主区）：
/// 顶部题干 + 模式前缀 + 进度 / 题型模板区 / 鼓励弹层 / 结算页。
///
/// phase 渲染分派；瞬时交互态（拖影/飞行动画）留在模板内部，
/// 不上引擎 state——避免高频 setState 打满全 Scaffold rebuild。
class TrainingScaffold extends ConsumerWidget {
  const TrainingScaffold({
    super.key,
    required this.courseId,
    required this.courseName,
  });

  final String courseId;
  final String courseName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final engine = ref.watch(roundEngineProvider.notifier);
    final state = ref.watch(roundEngineProvider);

    switch (state.phase) {
      case RoundPhase.sessionLoading:
        return const Center(child: CircularProgressIndicator());

      case RoundPhase.awaitingSetup:
        return SettingPanel(courseId: courseId, courseName: courseName);

      case RoundPhase.roundActive:
      case RoundPhase.hintRound:
        final round = state.currentRound;
        if (round == null) {
          return const Center(child: Text('回合数据缺失'));
        }
        final template =
            ref.watch(roundTemplateRegistryProvider).byKey(round.templateKey);
        final args = RoundTemplateArgs(
          round: round,
          engine: engine,
          guard: engine.guardOrNull ?? _fallbackGuard,
          toast: (msg) => _toast(context, msg),
          hintVisible: state.hintVisible,
        );
        return Stack(
          children: [
            Column(
              children: [
                _TopBar(state: state, round: round, courseName: courseName),
                Expanded(
                  child: template?.build(context, args) ??
                      const Center(child: Text('未知题型')),
                ),
              ],
            ),
            // 答对/答错的瞬时视觉反馈。
            if (state.lastVerdict != null)
              _VerdictFlash(kind: state.lastVerdict!),
            // 轻反馈模式（今日计划内的任务）：每 6 回合一次的星星奖励；
            // 自由练习保持原版「继续学习 / 更换内容」鼓励页。
            if (state.phase == RoundPhase.hintRound)
              state.lightFeedback
                  ? const LightFeedbackOverlay()
                  : HintRoundOverlay(
                      onContinue: engine.continueToNext,
                      onChangeSetting: engine.reopenSetup,
                    ),
          ],
        );

      case RoundPhase.sessionFinished:
        return _SessionFinished(state: state);
    }
  }

  static final AnswerGuard _fallbackGuard = AnswerGuard();

  void _toast(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(message),
        duration: const Duration(milliseconds: 1500),
        behavior: SnackBarBehavior.floating,
      ));
  }
}

/// 顶部栏：题干（模式前缀 + 文本）+ 进度「第 x/N 题」+ 课程名。
class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.state,
    required this.round,
    required this.courseName,
  });

  final RoundEngineState state;
  final TrainingRound round;
  final String courseName;

  @override
  Widget build(BuildContext context) {
    final mode = state.session?.mode;
    final prefix = mode?.label ?? '';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      color: const Color(0xFFF6E7C8),
      child: Row(
        children: [
          Text(
            courseName,
            style: const TextStyle(fontSize: 16, color: Color(0xFF8D6E63)),
          ),
          Expanded(
            child: Center(
              child: Text(
                '$prefix${round.questionString}',
                style: const TextStyle(
                    fontSize: 22, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
            ),
          ),
          Text(
            '第 ${state.roundIndex + 1}/${state.session?.maxRoundCount ?? 0} 题',
            style: const TextStyle(fontSize: 16, color: Color(0xFF8D6E63)),
          ),
        ],
      ),
    );
  }
}

/// 答对/答错瞬时反馈（对=绿色勾提示；错=红色叉提示）。
class _VerdictFlash extends StatelessWidget {
  const _VerdictFlash({required this.kind});

  final VerdictKind kind;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Center(
        child: Icon(
          kind == VerdictKind.correct ? Icons.check_circle : Icons.cancel,
          size: 120,
          color: kind == VerdictKind.correct
              ? const Color(0xAA4CAF50)
              : const Color(0x99E53935),
        ),
      ),
    );
  }
}

/// 会话结算页（对应 finishClock 收尾；无星级，totalMistakes 本地统计）。
class _SessionFinished extends ConsumerWidget {
  const _SessionFinished({required this.state});

  final RoundEngineState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mistakes = state.totalMistakes;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.emoji_events, size: 90, color: Color(0xFFFFC107)),
          const SizedBox(height: 16),
          const Text(
            '小朋友，非常棒！',
            style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            mistakes == 0 ? '一次都没有出错，太厉害了！' : '本次练习出错 $mistakes 次，继续加油！',
            style: const TextStyle(fontSize: 18, color: Color(0xFF616161)),
          ),
          const SizedBox(height: 28),
          AppButton(
            onPressed: () => Navigator.of(context).maybePop(),
            child: const Text('返回课程', style: TextStyle(fontSize: 18)),
          ),
        ],
      ),
    );
  }
}
