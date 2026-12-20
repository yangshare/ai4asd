import 'package:material_ui/material_ui.dart';

import '../../../../content/models/card_info.dart';
import '../../../../content/models/training_round.dart';
import '../../../../core/ui/placeholder_image.dart';
import '../../engine/answer_payload.dart';
import '../../engine/judging.dart';
import '../../engine/round_callbacks.dart';
import '../../widgets/mixins/hint_animation_mixin.dart';
import '../../widgets/verdict_badge.dart';

/// 逻辑思维新题型：选一选（logicChoice）。
///
/// 上部提示区（`round.promptCards` + `round.extra['promptStyle']`：
/// `single` 单张大图 / `row` 横排 / `pattern` 横排末尾追加「?」占位），
/// 下部一行选项卡：点选一张提交 [TapAnswer] 由引擎判定。
class LogicChoiceTemplate extends RoundTemplate {
  const LogicChoiceTemplate();

  @override
  String get id => 'logicChoice';

  @override
  Widget build(BuildContext context, RoundTemplateArgs args) =>
      _LogicChoiceView(args: args);
}

class _LogicChoiceView extends StatefulWidget {
  const _LogicChoiceView({required this.args});

  final RoundTemplateArgs args;

  @override
  State<_LogicChoiceView> createState() => _LogicChoiceViewState();
}

// 与 TapSelectTemplate / LogicMatchTemplate 一致：同一 State 跨回合复用，
// 给提示会新建 blink controller（旧的已 dispose），需多 ticker 的 mixin。
class _LogicChoiceViewState extends State<_LogicChoiceView>
    with TickerProviderStateMixin, HintAnimationMixin {
  Animation<double>? _blink;
  bool _blinking = false;

  /// 本次点选的卡片：用于把 ✓/✗ 锚定在被选卡上。
  CardInfo? _picked;

  @override
  void initState() {
    super.initState();
    _syncHint(widget.args.hintVisible);
  }

  @override
  void didUpdateWidget(covariant _LogicChoiceView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.args.round, widget.args.round)) {
      _picked = null; // 回合切换清空，防止旧选择串到新回合。
    }
    _syncHint(widget.args.hintVisible);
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

  @override
  Widget build(BuildContext context) {
    final round = widget.args.round;
    final verdict = widget.args.verdict;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          if (round.promptCards.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              // FittedBox 适配横屏平板/小视口的受限高度与宽度。
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: _buildPrompt(round),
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
                  children: [
                    for (var i = 0; i < round.questionCards.length; i++)
                      _buildOption(round.questionCards, i, verdict),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 同层卡片的 key 后缀：label 唯一时保持 `logic-option-<label>` 旧语义，
  /// 重复 label（如 20108 找规律提示卡 / 20116 找不同三张同图）加下标保证唯一。
  String _cardKeySuffix(List<CardInfo> cards, int index) {
    final label = cards[index].label;
    final duplicated = cards.where((c) => c.label == label).length > 1;
    return duplicated ? '$index-$label' : label;
  }

  Widget _buildPrompt(TrainingRound round) {
    final style = round.extra['promptStyle']?.toString() ?? 'single';
    final cards = round.promptCards;
    if (style == 'single') {
      final card = cards.first;
      return CardImage(
        key: ValueKey('logic-prompt-${card.label}'),
        url: card.url,
        label: card.label,
        size: 200,
      );
    }
    return Wrap(
      spacing: 16,
      runSpacing: 16,
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (var i = 0; i < cards.length; i++)
          CardImage(
            key: ValueKey('logic-prompt-${_cardKeySuffix(cards, i)}'),
            url: cards[i].url,
            label: cards[i].label,
            size: 120,
          ),
        if (style == 'pattern') const _PatternPlaceholder(),
      ],
    );
  }

  Widget _buildOption(List<CardInfo> cards, int index, VerdictKind? verdict) {
    final card = cards[index];
    final keySuffix = _cardKeySuffix(cards, index);
    final highlighted = widget.args.hintVisible && card.isCorrect;
    // 以实例身份锚定被点卡：重复 label 时不会同时叠到多张卡上。
    final badge = verdict != null && identical(card, _picked) ? verdict : null;
    return GestureDetector(
      key: ValueKey('logic-option-$keySuffix'),
      onTap: () => _pick(card),
      child: Stack(
        children: [
          _OptionCard(
            key: highlighted
                ? ValueKey('logic-option-hint-$keySuffix')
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

/// pattern 题型末尾的虚线圆角「?」占位框（120×120）。
class _PatternPlaceholder extends StatelessWidget {
  const _PatternPlaceholder();

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('logic-pattern-placeholder'),
      width: 120,
      height: 120,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: CustomPaint(
        foregroundPainter: const _DashedRoundedBorderPainter(
          color: Color(0xFF90CAF9),
        ),
        child: const Center(
          child: Text(
            '?',
            style: TextStyle(
              fontSize: 48,
              fontWeight: FontWeight.w600,
              color: Color(0xFF90CAF9),
            ),
          ),
        ),
      ),
    );
  }
}

/// 沿圆角矩形路径绘制虚线描边。
class _DashedRoundedBorderPainter extends CustomPainter {
  const _DashedRoundedBorderPainter({required this.color});

  final Color color;

  static const double _strokeWidth = 2;
  static const double _radius = 16;
  static const double _dashLength = 8;
  static const double _gapLength = 5;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(
        Offset.zero & size,
        const Radius.circular(_radius),
      ));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = _strokeWidth;
    const inset = 1.0;
    final dashed = Path();
    for (final metric in path.computeMetrics()) {
      var distance = inset;
      while (distance < metric.length) {
        final end = (distance + _dashLength).clamp(0.0, metric.length);
        dashed.addPath(metric.extractPath(distance, end), Offset.zero);
        distance += _dashLength + _gapLength;
      }
    }
    canvas.drawPath(dashed, paint);
  }

  @override
  bool shouldRepaint(covariant _DashedRoundedBorderPainter oldDelegate) =>
      oldDelegate.color != color;
}
