import 'package:material_ui/material_ui.dart';

import '../../../../content/models/card_info.dart';
import '../../../../core/ui/placeholder_image.dart';
import '../../engine/answer_payload.dart';
import '../../engine/round_callbacks.dart';
import '../../widgets/mixins/hint_animation_mixin.dart';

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

class _TapSelectViewState extends State<_TapSelectView>
    with SingleTickerProviderStateMixin, HintAnimationMixin {
  Animation<double>? _blink;
  bool _blinking = false;

  @override
  void didUpdateWidget(covariant _TapSelectView oldWidget) {
    super.didUpdateWidget(oldWidget);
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
    final args = widget.args;
    // 2 秒防抖锁：窗口内点击 → toast（对应 enableAnswer + lastClickTime）。
    if (!args.guard.tryAcquire()) {
      args.toast('不要点太快哦，请稍等2秒！');
      return;
    }
    args.engine.submitAnswer(TapAnswer(card));
  }

  @override
  Widget build(BuildContext context) {
    final round = widget.args.round;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: SingleChildScrollView(
          child: Wrap(
            spacing: 20,
            runSpacing: 20,
            alignment: WrapAlignment.center,
            children: [
              for (final card in round.questionCards)
                _AnswerCard(
                  card: card,
                  blink: card.isCorrect ? _blink : null,
                  highlighted: card.isCorrect && _blinking,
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
    required this.card,
    required this.highlighted,
    required this.blink,
    required this.onTap,
  });

  final CardInfo card;
  final bool highlighted;
  final Animation<double>? blink;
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

    return GestureDetector(
      onTap: onTap,
      child: animated,
    );
  }
}
