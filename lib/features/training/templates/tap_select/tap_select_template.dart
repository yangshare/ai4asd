import 'package:material_ui/material_ui.dart';

import '../../../../content/models/card_info.dart';
import '../../../../core/ui/placeholder_image.dart';
import '../../engine/answer_payload.dart';
import '../../engine/judging.dart';
import '../../engine/round_callbacks.dart';
import '../../widgets/card_order.dart';
import '../../widgets/mixins/hint_animation_mixin.dart';
import '../../widgets/verdict_badge.dart';

/// 模板1：点选配对（覆盖 G101/G3xx 主体——「哪个是 X？」候选卡点选）。
///
/// 交互（情报 05 §8.1）：题干语音「哪个是 X？」→ 下方 N 张候选卡 →
/// 点选 1 张 → onBtnAnswer → GameRoundCheck（防抖 2 秒）。
class TapSelectTemplate extends RoundTemplate {
  const TapSelectTemplate();

  @override
  String get id => 'tapSelect';

  @override
  Widget build(BuildContext context, RoundTemplateArgs args) =>
      _TapSelectView(args: args);
}

class _TapSelectView extends StatefulWidget {
  const _TapSelectView({required this.args});

  final RoundTemplateArgs args;

  @override
  State<_TapSelectView> createState() => _TapSelectViewState();
}

// 听指令一屏多回合复用同一 State，每个回合的「给提示」都会新建 blink
// controller（旧的已 dispose），必须用可多 ticker 的 TickerProviderStateMixin。
class _TapSelectViewState extends State<_TapSelectView>
    with TickerProviderStateMixin, HintAnimationMixin {
  Animation<double>? _blink;
  bool _blinking = false;

  /// 本次点击的卡片：用于把 ✓/✗ 锚定在被点卡上。
  CardInfo? _picked;

  @override
  void didUpdateWidget(covariant _TapSelectView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.args.round, widget.args.round)) {
      _picked = null; // 回合切换清空，防止旧点击串到新回合。
    }
    _syncHint(widget.args.hintVisible);
  }

  @override
  void initState() {
    super.initState();
    _syncHint(widget.args.hintVisible);
  }

  /// hintVisible=true → 高亮并闪烁正确卡；false → 停止。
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

  void _onTap(CardInfo card) {
    // 防抖唯一由引擎负责（引擎 submitAnswer 内部持锁 + toast）。
    // 模板不要自行再加锁，否则同一时间戳的第二次 tryAcquire 会静默拒绝
    // 真实点击（「点了没反应」）。
    // 反馈窗口内（verdict != null）不更新 _picked：图标不随连点漂移。
    if (widget.args.verdict == null) {
      setState(() => _picked = card);
    }
    widget.args.engine.submitAnswer(TapAnswer(card));
  }

  @override
  Widget build(BuildContext context) {
    final round = widget.args.round;
    final verdict = widget.args.verdict;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: SingleChildScrollView(
          child: Wrap(
            spacing: 20,
            runSpacing: 20,
            alignment: WrapAlignment.center,
            children: [
              for (final card in orderedCards(round))
                _AnswerCard(
                  key: ValueKey('answer-card-${card.label}'),
                  card: card,
                  blink: card.isCorrect ? _blink : null,
                  highlighted: card.isCorrect && _blinking,
                  badge: verdict != null && card.label == _picked?.label
                      ? verdict
                      : null,
                  onTap: () => _onTap(card),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AnswerCard extends StatelessWidget {
  const _AnswerCard({
    super.key,
    required this.card,
    required this.highlighted,
    required this.blink,
    required this.badge,
    required this.onTap,
  });

  final CardInfo card;
  final bool highlighted;
  final Animation<double>? blink;

  /// 非空时在卡片内叠加 ✓/✗（不改变卡片尺寸）。
  final VerdictKind? badge;
  final VoidCallback onTap;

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
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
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
    );

    final blink = this.blink;
    final animated = highlighted && blink != null
        ? FadeTransition(opacity: blink, child: cardWidget)
        : cardWidget;
    final badge = this.badge;

    return GestureDetector(
      onTap: onTap,
      child: Stack(
        children: [
          animated,
          if (badge != null)
            Positioned.fill(child: VerdictBadge(kind: badge)),
        ],
      ),
    );
  }
}
