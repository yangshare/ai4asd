import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../content/models/training_mode.dart';
import '../../content/models/training_round.dart';
import '../../core/audio/audio_assets.dart';
import '../../core/ui/app_button.dart';
import '../../core/ui/placeholder_image.dart';
import '../training/engine/round_callbacks.dart';
import '../training/engine/round_engine.dart';
import '../training/engine/round_engine_state.dart';
import '../training/engine/template_registry.dart';
import '../training/templates/say_word/say_word_template.dart';
import 'practice_domain.dart';
import 'practice_template.dart';

/// 练习专用训练壳（规格 §5.4 / §7）：顶栏（领域/题干/进度/卡片数切换）+
/// 示范卡门 + 模板分派（反馈图标由模板锚定在卡片上）+ 结算。
///
/// 与今日计划训练壳的差异：不挂设置面板、不弹鼓励层；
/// 结算页提供「再练一次 / 换内容 / 返回练习」。
class PracticeScaffold extends ConsumerStatefulWidget {
  const PracticeScaffold({
    super.key,
    required this.domain,
    required this.categoryName,
    required this.template,
    required this.onRestart,
    required this.onBackToSelect,
    required this.onBackToHome,
    required this.onCardCountChanged,
  });

  final PracticeDomain domain;
  final String categoryName;
  final PracticeTemplate template;
  final VoidCallback onRestart;
  final VoidCallback onBackToSelect;
  final VoidCallback onBackToHome;
  final ValueChanged<int> onCardCountChanged;

  /// 教学(初) 示范卡停留时长。
  static const Duration teachCardDuration = Duration(milliseconds: 1500);

  @override
  ConsumerState<PracticeScaffold> createState() => _PracticeScaffoldState();
}

class _PracticeScaffoldState extends ConsumerState<PracticeScaffold> {
  @override
  Widget build(BuildContext context) {
    final engine = ref.watch(roundEngineProvider.notifier);
    final state = ref.watch(roundEngineProvider);
    final template = widget.template;

    switch (state.phase) {
      case RoundPhase.sessionLoading:
        return const Center(child: CircularProgressIndicator());

      case RoundPhase.awaitingSetup:
        return _PracticeMessage(
          message: '无法开始练习',
          onBack: widget.onBackToHome,
        );

      case RoundPhase.roundActive:
      case RoundPhase.hintRound:
        final round = state.currentRound;
        if (round == null) {
          return _PracticeMessage(
            message: '回合数据缺失',
            onBack: widget.onBackToHome,
          );
        }
        final args = RoundTemplateArgs(
          round: round,
          engine: engine,
          toast: (msg) => _toast(context, msg),
          hintVisible: state.hintVisible,
          verdict: state.lastVerdict,
        );
        final body = round.templateKey == PracticeTemplate.sayWord.id
            ? SayWordTemplate(
                onHint: _playHint,
                showQuestion: false,
              ).build(context, args)
            : ref
                    .watch(roundTemplateRegistryProvider)
                    .byKey(round.templateKey)
                    ?.build(context, args) ??
                const Center(child: Text('未知题型'));
        final teachActive = state.session?.mode == TrainingMode.teachEasy &&
            (template == PracticeTemplate.tapSelect ||
                template == PracticeTemplate.listenTap);
        return Column(
          children: [
            _TopBar(
              categoryName: widget.categoryName,
              template: template,
              state: state,
              round: round,
              onCardCountChanged: widget.onCardCountChanged,
            ),
            Expanded(
              child: _TeachCardGate(
                active: teachActive,
                round: round,
                child: body,
              ),
            ),
          ],
        );

      case RoundPhase.sessionFinished:
        return _PracticeFinished(
          totalRounds: state.session?.maxRoundCount ?? 0,
          mistakes: state.totalMistakes,
          onRestart: widget.onRestart,
          onBackToSelect: widget.onBackToSelect,
          onBackToHome: widget.onBackToHome,
        );
    }
  }

  /// 「给提示」示范音：播当前回合的词音（认一认模板的 onHint 钩子）。
  void _playHint() {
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

/// 顶栏：类别 · 题型 / 模式与题干 / 第 x/N 题 + 卡片数切换。
class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.categoryName,
    required this.template,
    required this.state,
    required this.round,
    required this.onCardCountChanged,
  });

  final String categoryName;
  final PracticeTemplate template;
  final RoundEngineState state;
  final TrainingRound round;
  final ValueChanged<int> onCardCountChanged;

  @override
  Widget build(BuildContext context) {
    final session = state.session;
    final modeLabel = switch (session?.mode) {
      TrainingMode.general => '泛化',
      TrainingMode.teachEasy || TrainingMode.teachHard => '教学',
      null => '',
    };
    final question = switch (template) {
      PracticeTemplate.tapSelect || PracticeTemplate.dragDrop =>
        round.questionString,
      PracticeTemplate.listenTap => '听一听，点一点',
      PracticeTemplate.sayWord => round.questionString,
    };
    final center = question.isEmpty ? '' : '$modeLabel：$question';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      color: const Color(0xFFF6E7C8),
      child: Row(
        children: [
          Flexible(
            child: Text(
              '$categoryName · ${template.title}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16, color: Color(0xFF8D6E63)),
            ),
          ),
          Expanded(
            flex: 2,
            child: Center(
              child: Text(
                center,
                key: const ValueKey('practice-question'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '第 ${state.roundIndex + 1}/${session?.maxRoundCount ?? 0} 题',
                style: const TextStyle(
                  fontSize: 16,
                  color: Color(0xFF8D6E63),
                ),
              ),
              if (template.supportsCardCount) ...[
                const SizedBox(width: 8),
                _CardCountSelector(
                  current: state.cardCount,
                  onChanged: onCardCountChanged,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// 候选卡数切换：2张 / 3张 / 4张（仅 tapSelect / listenTap 显示）。
class _CardCountSelector extends StatelessWidget {
  const _CardCountSelector({required this.current, required this.onChanged});

  final int current;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final n in const [2, 3, 4])
          InkWell(
            key: ValueKey('card-count-$n'),
            borderRadius: BorderRadius.circular(18),
            onTap: () => onChanged(n),
            child: Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: n == current ? const Color(0xFFCDE7FF) : null,
                border: Border.all(
                  color: n == current
                      ? const Color(0xFF4A90D9)
                      : Colors.transparent,
                ),
              ),
              child: Text(
                '$n张',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight:
                      n == current ? FontWeight.bold : FontWeight.normal,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// 教学(初) 示范卡门：先展示正确卡 1500ms，再放行真实题目。
class _TeachCardGate extends StatefulWidget {
  const _TeachCardGate({
    required this.active,
    required this.round,
    required this.child,
  });

  final bool active;
  final TrainingRound round;
  final Widget child;

  @override
  State<_TeachCardGate> createState() => _TeachCardGateState();
}

class _TeachCardGateState extends State<_TeachCardGate> {
  Timer? _timer;
  bool _show = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(covariant _TeachCardGate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active ||
        !identical(oldWidget.round, widget.round)) {
      _start();
    }
  }

  void _start() {
    _timer?.cancel();
    if (widget.active) {
      _show = true;
      _timer = Timer(PracticeScaffold.teachCardDuration, () {
        if (mounted) setState(() => _show = false);
      });
    } else {
      _show = false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_show) return widget.child;
    final cards = widget.round.questionCards;
    final card = cards.firstWhere((c) => c.isCorrect, orElse: () => cards.first);
    return Center(
      key: const ValueKey('teach-card'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
            ),
            child: CardImage(url: card.url, label: card.label, size: 220),
          ),
          const SizedBox(height: 12),
          Text(
            card.label,
            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }
}

/// 结算页（规格 §7）：再练一次 / 换内容 / 返回练习。
class _PracticeFinished extends StatelessWidget {
  const _PracticeFinished({
    required this.totalRounds,
    required this.mistakes,
    required this.onRestart,
    required this.onBackToSelect,
    required this.onBackToHome,
  });

  final int totalRounds;
  final int mistakes;
  final VoidCallback onRestart;
  final VoidCallback onBackToSelect;
  final VoidCallback onBackToHome;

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
                onPressed: onBackToSelect,
                child: const Text('换内容'),
              ),
              OutlinedButton(
                onPressed: onBackToHome,
                child: const Text('返回练习'),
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
