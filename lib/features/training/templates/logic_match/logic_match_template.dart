import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../content/models/card_info.dart';
import '../../../../core/ui/placeholder_image.dart';
import '../../engine/answer_payload.dart';
import '../../engine/judging.dart';
import '../../engine/round_callbacks.dart';
import '../../widgets/mixins/hint_animation_mixin.dart';
import '../../widgets/verdict_badge.dart';

/// 逻辑思维新题型：配一配（logicMatch）。
///
/// 交互：上部提示卡（大号卡）可拖拽；下部一行选项卡（点选或拖放落点均可），
/// 把提示卡拖到 / 点到与它一致的选项 → 提交 [TapAnswer] 由引擎判定。
class LogicMatchTemplate extends RoundTemplate {
  const LogicMatchTemplate();

  @override
  String get id => 'logicMatch';

  @override
  Widget build(BuildContext context, RoundTemplateArgs args) =>
      _LogicMatchView(args: args);
}

/// 提示卡最大边长（受限视口下按可用高度/宽度等比缩小）。
const double _promptCardSize = 200;

/// 选项卡尺寸；选项卡之间至少留一张卡宽的空隙，防止丢在两卡之间也命中。
const double _optionCardWidth = 174;
const double _optionCardHeight = 180;

/// 提示卡区与选项卡区之间的固定间隙：两区均为 Expanded，矮视口下各自
/// 被卡片占满，若不预留间隙会零距离贴在一起（约 970×576 逻辑视口即如此）。
const double _sectionGap = 24;

class _LogicMatchView extends StatefulWidget {
  const _LogicMatchView({required this.args});

  final RoundTemplateArgs args;

  @override
  State<_LogicMatchView> createState() => _LogicMatchViewState();
}

// 与 TapSelectTemplate 一致：同一 State 跨回合复用，给提示会新建 blink
// controller（旧的已 dispose），必须用可多 ticker 的 TickerProviderStateMixin。
class _LogicMatchViewState extends State<_LogicMatchView>
    with TickerProviderStateMixin, HintAnimationMixin {
  Animation<double>? _blink;
  bool _blinking = false;

  /// 本次选中（点选或落点）的卡片：用于把 ✓/✗ 锚定在被选卡上。
  CardInfo? _picked;

  @override
  void initState() {
    super.initState();
    _syncHint(widget.args.hintVisible);
  }

  @override
  void didUpdateWidget(covariant _LogicMatchView oldWidget) {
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
    // 防抖唯一由引擎负责；反馈窗口内（verdict != null）不更新 _picked，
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
    final prompt = round.promptCards.isEmpty ? null : round.promptCards.first;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          // 提示卡（可拖拽）。由 LayoutBuilder 显式算好缩放后的尺寸并同时
          // 用于静态卡与拖拽 feedback，避免 feedback 脱离 FittedBox 后按
          // 原始 200 尺寸绘制，看起来比静态卡大。
          Expanded(
            child: prompt == null
                ? const SizedBox.shrink()
                : LayoutBuilder(
                    builder: (context, constraints) {
                      final size = math.min(
                        _promptCardSize,
                        math.min(constraints.maxWidth, constraints.maxHeight),
                      );
                      return Center(
                        child: Draggable<CardInfo>(
                          key: const ValueKey('logic-prompt-card'),
                          data: prompt,
                          feedback: Material(
                            color: Colors.transparent,
                            child: _PromptCard(
                              card: prompt,
                              size: size,
                              elevated: true,
                            ),
                          ),
                          childWhenDragging: Opacity(
                            opacity: 0.35,
                            child: _PromptCard(card: prompt, size: size),
                          ),
                          child: _PromptCard(card: prompt, size: size),
                        ),
                      );
                    },
                  ),
          ),
          // 预留固定间隙，保证矮视口下提示卡与选项卡不贴边。
          const SizedBox(height: _sectionGap),
          // 选项卡（点选 / 拖放落点）。卡片之间留出一张卡宽的空隙，
          // 避免把卡丢在两卡中间靠正确项一侧也能命中；FittedBox 让 2/3/4 张
          // 单行整体缩放适配。
          Expanded(
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < round.questionCards.length; i++) ...[
                      if (i > 0) const SizedBox(width: _optionCardWidth),
                      _buildOption(round.questionCards[i], verdict),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOption(CardInfo card, VerdictKind? verdict) {
    final highlighted = widget.args.hintVisible && card.isCorrect;
    final badge = verdict != null && card.label == _picked?.label
        ? verdict
        : null;
    return GestureDetector(
      key: ValueKey('logic-option-${card.label}'),
      onTap: () => _pick(card),
      child: DragTarget<CardInfo>(
        // 反馈窗口内不再接收落点（与点选防抖一致）。
        onWillAcceptWithDetails: (_) => verdict == null,
        onAcceptWithDetails: (_) => _pick(card),
        builder: (ctx, candidate, rejected) {
          final cardWidget = Container(
            key: highlighted
                ? ValueKey('logic-option-hint-${card.label}')
                : null,
            width: _optionCardWidth,
            height: _optionCardHeight,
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
                    color: Color(0x22000000),
                    blurRadius: 8,
                    offset: Offset(0, 4)),
              ],
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CardImage(url: card.url, label: card.label, size: 140),
                  const SizedBox(height: 6),
                  Text(
                    card.label,
                    style: const TextStyle(
                        fontSize: 20, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          );
          final blink = _blink;
          final animated = highlighted && _blinking && blink != null
              ? FadeTransition(opacity: blink, child: cardWidget)
              : cardWidget;
          return Stack(
            children: [
              animated,
              if (badge != null)
                Positioned.fill(child: VerdictBadge(kind: badge)),
            ],
          );
        },
      ),
    );
  }
}

/// 提示卡（最大 200×200）：静态卡与拖拽 feedback 共用同一 [size]，
/// 受限视口下内部整体等比缩小，保证拖动时不变大。
class _PromptCard extends StatelessWidget {
  const _PromptCard({
    required this.card,
    required this.size,
    this.elevated = false,
  });

  final CardInfo card;
  final double size;
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Container(
          width: _promptCardSize,
          height: _promptCardSize,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFF90CAF9), width: 2),
            boxShadow: elevated
                ? const [
                    BoxShadow(
                        color: Color(0x44000000),
                        blurRadius: 14,
                        offset: Offset(0, 6)),
                  ]
                : const [],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CardImage(url: card.url, label: card.label, size: 140),
              const SizedBox(height: 6),
              Text(
                card.label,
                style: const TextStyle(
                    fontSize: 20, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
