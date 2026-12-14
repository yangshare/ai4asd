import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../content/models/training_round.dart';
import '../../core/audio/audio_assets.dart';
import '../../core/ui/app_button.dart';
import '../training/engine/judging.dart';
import '../training/engine/round_callbacks.dart';
import '../training/engine/round_engine.dart';
import '../training/engine/round_engine_state.dart';
import '../training/engine/template_registry.dart';
import '../training/templates/say_word/say_word_template.dart';
import 'practice_template.dart';

/// 补练专用训练壳（规格 §4.4）：顶部信息条 + 模板分派 + 瞬时反馈 + 结算。
///
/// 与旧 TrainingScaffold 的差异：不挂设置面板、不弹鼓励层；
/// 结算页提供「再练一次 / 换个题型 / 返回类别」。
class PracticeScaffold extends ConsumerWidget {
  const PracticeScaffold({
    super.key,
    required this.categoryName,
    required this.template,
    required this.onRestart,
    required this.onChangeTemplate,
    required this.onBackToCategories,
  });

  final String categoryName;
  final PracticeTemplate template;
  final VoidCallback onRestart;
  final VoidCallback onChangeTemplate;
  final VoidCallback onBackToCategories;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final engine = ref.watch(roundEngineProvider.notifier);
    final state = ref.watch(roundEngineProvider);

    switch (state.phase) {
      case RoundPhase.sessionLoading:
        return const Center(child: CircularProgressIndicator());

      case RoundPhase.awaitingSetup:
        return _PracticeMessage(
          message: '无法开始练习',
          onBack: onBackToCategories,
        );

      case RoundPhase.roundActive:
      case RoundPhase.hintRound:
        final round = state.currentRound;
        if (round == null) {
          return _PracticeMessage(
            message: '回合数据缺失',
            onBack: onBackToCategories,
          );
        }
        final args = RoundTemplateArgs(
          round: round,
          engine: engine,
          toast: (msg) => _toast(context, msg),
          hintVisible: state.hintVisible,
        );
        final body = round.templateKey == PracticeTemplate.sayWord.id
            ? SayWordTemplate(onHint: () => _playHint(ref)).build(context, args)
            : ref
                    .watch(roundTemplateRegistryProvider)
                    .byKey(round.templateKey)
                    ?.build(context, args) ??
                const Center(child: Text('未知题型'));
        return Stack(
          children: [
            Column(
              children: [
                _TopBar(
                  categoryName: categoryName,
                  templateTitle: template.title,
                  state: state,
                  round: round,
                ),
                Expanded(child: body),
              ],
            ),
            // 答对/答错的瞬时视觉反馈（复用引擎 VerdictKind）。
            if (state.lastVerdict != null)
              _VerdictFlash(kind: state.lastVerdict!),
          ],
        );

      case RoundPhase.sessionFinished:
        return _PracticeFinished(
          totalRounds: state.session?.maxRoundCount ?? 0,
          mistakes: state.totalMistakes,
          onRestart: onRestart,
          onChangeTemplate: onChangeTemplate,
          onBackToCategories: onBackToCategories,
        );
    }
  }

  /// 「给提示」示范音：播当前回合的词音（认一认模板的 onHint 钩子）。
  void _playHint(WidgetRef ref) {
    final round = ref.read(roundEngineProvider).currentRound;
    final wordAudio = round?.extra['wordAudio']?.toString();
    if (wordAudio == null || wordAudio.isEmpty) return;
    ref.read(audioServiceProvider).playQuestion([wordAudio]);
  }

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

/// 顶部信息条：类别名 · 题型名 / 题干 / 第 x/N 题。
class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.categoryName,
    required this.templateTitle,
    required this.state,
    required this.round,
  });

  final String categoryName;
  final String templateTitle;
  final RoundEngineState state;
  final TrainingRound round;

  @override
  Widget build(BuildContext context) {
    final middle = switch (round.templateKey) {
      'tapSelect' || 'dragDrop' => round.questionString,
      'listenTap' => '听一听，点一点',
      // sayWord 模板内已有「这是什么？」题干，这里不再重复。
      _ => '',
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      color: const Color(0xFFF6E7C8),
      child: Row(
        children: [
          Text(
            '$categoryName · $templateTitle',
            style: const TextStyle(fontSize: 16, color: Color(0xFF8D6E63)),
          ),
          Expanded(
            child: Center(
              child: Text(
                middle,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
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

/// 答对/答错瞬时反馈（对=绿色勾；错=红色叉）。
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

/// 结算页（规格 §6.4）：再练一次 / 换个题型 / 返回类别。
class _PracticeFinished extends StatelessWidget {
  const _PracticeFinished({
    required this.totalRounds,
    required this.mistakes,
    required this.onRestart,
    required this.onChangeTemplate,
    required this.onBackToCategories,
  });

  final int totalRounds;
  final int mistakes;
  final VoidCallback onRestart;
  final VoidCallback onChangeTemplate;
  final VoidCallback onBackToCategories;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.emoji_events, size: 90, color: Color(0xFFFFC107)),
          const SizedBox(height: 16),
          const Text(
            '练完啦！',
            style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text('本次 $totalRounds 题', style: const TextStyle(fontSize: 18)),
          const SizedBox(height: 4),
          Text(
            mistakes == 0 ? '一次都没错，太棒了！' : '出错 $mistakes 次，继续加油！',
            style: const TextStyle(fontSize: 18, color: Color(0xFF616161)),
          ),
          const SizedBox(height: 28),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              AppButton(
                onPressed: onRestart,
                child: const Text('再练一次', style: TextStyle(fontSize: 18)),
              ),
              OutlinedButton(
                onPressed: onChangeTemplate,
                child: const Text('换个题型'),
              ),
              OutlinedButton(
                onPressed: onBackToCategories,
                child: const Text('返回类别'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 异常态提示（无法开始 / 词库失败 / 类别词不足）。
class _PracticeMessage extends StatelessWidget {
  const _PracticeMessage({required this.message, required this.onBack});

  final String message;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(message, style: const TextStyle(fontSize: 20)),
          const SizedBox(height: 16),
          OutlinedButton(onPressed: onBack, child: const Text('返回')),
        ],
      ),
    );
  }
}
