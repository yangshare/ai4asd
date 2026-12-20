import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../content/models/card_info.dart';
import '../../../../content/models/training_round.dart';
import '../../../../core/ui/placeholder_image.dart';
import '../../engine/answer_payload.dart';
import '../../engine/judging.dart';
import '../../engine/round_callbacks.dart';
import '../../widgets/mixins/hint_animation_mixin.dart';
import '../../widgets/verdict_badge.dart';

/// 逻辑思维新题型：记一记（logicMemory）。
///
/// 两阶段状态机：先展示 [TrainingRound.promptCards]（3 张要记的卡）约
/// `extra['showMs']`（缺省 2000ms）；到时后隐藏被藏卡、显示其余卡 +
/// 「?」空位，下方展示 [TrainingRound.questionCards] 选项，点选项提交
/// [TapAnswer] 由引擎判定。
class LogicMemoryTemplate extends RoundTemplate {
  const LogicMemoryTemplate();

  @override
  String get id => 'logicMemory';

  @override
  Widget build(BuildContext context, RoundTemplateArgs args) =>
      _LogicMemoryView(args: args);
}

class _LogicMemoryView extends StatefulWidget {
  const _LogicMemoryView({required this.args});

  final RoundTemplateArgs args;

  @override
  State<_LogicMemoryView> createState() => _LogicMemoryViewState();
}

// 与 TapSelectTemplate / LogicChoiceTemplate 一致：同一 State 跨回合复用，
// 给提示会新建 blink controller（旧的已 dispose），需多 ticker 的 mixin。
class _LogicMemoryViewState extends State<_LogicMemoryView>
    with TickerProviderStateMixin, HintAnimationMixin {
  bool _showMemorize = true;
  Timer? _timer;

  Animation<double>? _blink;
  bool _blinking = false;

  /// 本次点选的卡片：用于把 ✓/✗ 锚定在被选选项上。
  CardInfo? _picked;

  @override
  void initState() {
    super.initState();
    _startMemorizeTimer();
    _syncHint(widget.args.hintVisible);
  }

  @override
  void didUpdateWidget(covariant _LogicMemoryView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.args.round, widget.args.round)) {
      _picked = null; // 回合切换清空，防止旧选择串到新回合。
      _startMemorizeTimer(); // 回到记住阶段并重启计时。
    }
    _syncHint(widget.args.hintVisible);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  int _showMsOf(TrainingRound round) =>
      (round.extra['showMs'] as num?)?.toInt() ?? 2000;

  /// 进入记住阶段并（重新）开始 [showMs] 计时。
  void _startMemorizeTimer() {
    _timer?.cancel();
    _showMemorize = true;
    _timer = Timer(
      Duration(milliseconds: _showMsOf(widget.args.round)),
      () {
        if (mounted) setState(() => _showMemorize = false);
      },
    );
  }

  /// hintVisible=true → 高亮并闪烁正确选项；false → 停止。
  void _syncHint(bool hintVisible) {
    if (hintVisible && !_blinking) {
      setState(() {
        _blinking = true;
        _blink = startBlink();
      });
    } else if (!hintVisible && _blinking) {
      setState(() {
        _blinking = false;
        stopBlink();
        _blink = null;
      });
    }
  }

  void _pick(CardInfo card) {
    // 反馈窗口内（verdict != null）不更新 _picked，
    // 徽标不随连点漂移（与 TapSelectTemplate 一致）。
    if (widget.args.verdict == null) {
      setState(() => _picked = card);
    }
    widget.args.engine.submitAnswer(TapAnswer(card));
  }

  /// 被藏卡 = `isCorrect` 选项；缺失/全错时退回首项，空选项返回 null。
  CardInfo? _correctOptionOf(TrainingRound round) {
    if (round.questionCards.isEmpty) return null;
    return round.questionCards.firstWhere(
      (c) => c.isCorrect,
      orElse: () => round.questionCards.first,
    );
  }

  @override
  Widget build(BuildContext context) {
    final round = widget.args.round;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: _showMemorize ? _buildMemorize(round) : _buildQuestion(round),
    );
  }

  /// 记住阶段：提示文案 + 一排全部 promptCards（含被藏卡）。
  Widget _buildMemorize(TrainingRound round) {
    return Column(
      children: [
        const Text(
          '记住它们哦',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w600,
            color: Color(0xFF1976D2),
          ),
        ),
        const SizedBox(height: 16),
        Expanded(
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < round.promptCards.length; i++) ...[
                    if (i > 0) const SizedBox(width: 20),
                    _PromptCard(card: round.promptCards[i]),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// 提问阶段：上方其余卡 + 「?」空位；下方选项卡。
  Widget _buildQuestion(TrainingRound round) {
    final hiddenLabel = _correctOptionOf(round)?.label;
    final remaining = [
      for (final card in round.promptCards)
        if (card.label != hiddenLabel) card,
    ];
    final verdict = widget.args.verdict;
    return Column(
      children: [
        // 剩余卡 + 「?」空位；FittedBox 适配横屏平板/小视口的受限空间。
        Expanded(
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < remaining.length; i++) ...[
                    if (i > 0) const SizedBox(width: 16),
                    _RemainingCard(
                      key: ValueKey(
                          'logic-memory-remaining-${remaining[i].label}'),
                      card: remaining[i],
                    ),
                  ],
                  if (remaining.isNotEmpty) const SizedBox(width: 16),
                  const _MissingPlaceholder(),
                ],
              ),
            ),
          ),
        ),
        // 选项一行 Wrap；FittedBox 让 2/3/4 张在受限空间内等比缩放。
        Expanded(
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Wrap(
                spacing: 16,
                runSpacing: 16,
                alignment: WrapAlignment.center,
                runAlignment: WrapAlignment.center,
                children: [
                  for (final card in round.questionCards)
                    _buildOption(card, verdict),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildOption(CardInfo card, VerdictKind? verdict) {
    final highlighted = widget.args.hintVisible && card.isCorrect;
    final badge =
        verdict != null && card.label == _picked?.label ? verdict : null;
    return GestureDetector(
      key: ValueKey('logic-option-${card.label}'),
      onTap: () => _pick(card),
      child: Stack(
        children: [
          _OptionCard(
            key: highlighted
                ? ValueKey('logic-option-hint-${card.label}')
                : null,
            card: card,
            highlighted: highlighted,
            blink: _blinking ? _blink : null,
          ),
          if (badge != null)
            Positioned.fill(child: VerdictBadge(kind: badge)),
        ],
      ),
    );
  }
}

/// 记住阶段的大卡（180×200）：提示卡面 140 + label。
class _PromptCard extends StatelessWidget {
  const _PromptCard({required this.card});

  final CardInfo card;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 180,
      height: 200,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF90CAF9), width: 2),
        boxShadow: const [
          BoxShadow(
              color: Color(0x22000000), blurRadius: 8, offset: Offset(0, 4)),
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CardImage(url: card.url, label: card.label, size: 140),
          const SizedBox(height: 8),
          Text(
            card.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

/// 提问阶段的剩余卡（140×160）：缩略卡面 + label。
class _RemainingCard extends StatelessWidget {
  const _RemainingCard({super.key, required this.card});

  final CardInfo card;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 140,
      height: 160,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF90CAF9), width: 2),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CardImage(url: card.url, label: card.label, size: 100),
          const SizedBox(height: 6),
          Text(
            card.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

/// 提问阶段末尾的「?」空位占位框（140×160）。
class _MissingPlaceholder extends StatelessWidget {
  const _MissingPlaceholder();

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('logic-memory-missing'),
      width: 140,
      height: 160,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF90CAF9), width: 2),
      ),
      child: const Center(
        child: Text(
          '?',
          style: TextStyle(
            fontSize: 56,
            fontWeight: FontWeight.w600,
            color: Color(0xFF90CAF9),
          ),
        ),
      ),
    );
  }
}

/// 选项卡（200×220）：外观与 TapSelectTemplate 的候选卡一致。
class _OptionCard extends StatelessWidget {
  const _OptionCard({
    super.key,
    required this.card,
    required this.highlighted,
    this.blink,
  });

  final CardInfo card;
  final bool highlighted;
  final Animation<double>? blink;

  @override
  Widget build(BuildContext context) {
    final cardWidget = Container(
      width: 200,
      height: 220,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: highlighted
              ? const Color(0xFFFF9800)
              : const Color(0xFFE0E0E0),
          width: highlighted ? 4 : 2,
        ),
        boxShadow: const [
          BoxShadow(
              color: Color(0x22000000), blurRadius: 8, offset: Offset(0, 4)),
        ],
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CardImage(url: card.url, label: card.label, size: 140),
            const SizedBox(height: 8),
            Text(
              card.label,
              style:
                  const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
    final blink = this.blink;
    if (highlighted && blink != null) {
      return FadeTransition(opacity: blink, child: cardWidget);
    }
    return cardWidget;
  }
}
