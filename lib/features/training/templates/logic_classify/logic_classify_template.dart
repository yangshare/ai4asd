import 'package:material_ui/material_ui.dart';

import '../../../../content/models/card_info.dart';
import '../../../../core/ui/placeholder_image.dart';
import '../../engine/answer_payload.dart';
import '../../engine/judging.dart';
import '../../engine/round_callbacks.dart';
import '../../widgets/verdict_badge.dart';

/// 逻辑思维新题型：分一分（logicClassify）。
///
/// 交互：上部一行筐（`round.destCards`），下部物品卡池
/// （`round.questionCards`，`extra['bin']` = 正确筐 label）；把物品拖进筐，
/// 全部放完后模板自判提交 [VerdictAnswer] 由引擎判定。
class LogicClassifyTemplate extends RoundTemplate {
  const LogicClassifyTemplate();

  @override
  String get id => 'logicClassify';

  @override
  Widget build(BuildContext context, RoundTemplateArgs args) =>
      _LogicClassifyView(args: args);
}

class _LogicClassifyView extends StatefulWidget {
  const _LogicClassifyView({required this.args});

  final RoundTemplateArgs args;

  @override
  State<_LogicClassifyView> createState() => _LogicClassifyViewState();
}

class _LogicClassifyViewState extends State<_LogicClassifyView> {
  /// 已放置：物品 label → 筐 label。
  final Map<String, String> _placed = {};

  @override
  void didUpdateWidget(covariant _LogicClassifyView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.args.round, widget.args.round)) {
      _placed.clear(); // 回合切换清空，防止旧摆放串到新回合。
    } else if (oldWidget.args.verdict != null &&
        widget.args.verdict == null) {
      _placed.clear(); // 解锁（反馈窗口结束）清空重来。
    }
  }

  void _onAccept(CardInfo item, CardInfo bin) {
    setState(() => _placed[item.label] = bin.label);
    final round = widget.args.round;
    if (_placed.length == round.questionCards.length) {
      final allCorrect =
          round.questionCards.every((c) => _placed[c.label] == c.extra['bin']);
      widget.args.engine.submitAnswer(VerdictAnswer(correct: allCorrect));
    }
  }

  @override
  Widget build(BuildContext context) {
    final round = widget.args.round;
    final verdict = widget.args.verdict;
    final pool = [
      for (final card in round.questionCards)
        if (!_placed.containsKey(card.label)) card,
    ];
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          // 筐区：FittedBox 适配横屏平板/小视口的受限高度与宽度。
          Expanded(
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final bin in round.destCards)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: _buildBin(bin, verdict),
                      ),
                  ],
                ),
              ),
            ),
          ),
          // 物品卡池（未放置的物品）。
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) => Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SizedBox(
                    width: constraints.maxWidth,
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      runAlignment: WrapAlignment.center,
                      children: [
                        for (final card in pool)
                          Draggable<CardInfo>(
                            key: ValueKey('logic-item-${card.label}'),
                            data: card,
                            feedback: Material(
                              color: Colors.transparent,
                              child: _ItemCard(card: card, dragging: true),
                            ),
                            childWhenDragging: Opacity(
                              opacity: 0.35,
                              child: _ItemCard(card: card),
                            ),
                            child: _ItemCard(card: card),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBin(CardInfo bin, VerdictKind? verdict) {
    final round = widget.args.round;
    final placedItems = [
      for (final card in round.questionCards)
        if (_placed[card.label] == bin.label) card,
    ];
    final hasUnplacedForBin = round.questionCards.any(
      (c) => !_placed.containsKey(c.label) && c.extra['bin'] == bin.label,
    );
    final highlighted = widget.args.hintVisible && hasUnplacedForBin;
    final hasWrongItem = placedItems.any((c) => c.extra['bin'] != bin.label);
    final badge = verdict == VerdictKind.correct
        ? VerdictKind.correct
        : (verdict == VerdictKind.incorrect && hasWrongItem
            ? VerdictKind.incorrect
            : null);
    return DragTarget<CardInfo>(
      key: ValueKey('logic-bin-${bin.label}'),
      onWillAcceptWithDetails: (_) => widget.args.verdict == null,
      onAcceptWithDetails: (details) => _onAccept(details.data, bin),
      builder: (context, candidate, rejected) {
        final hovering = candidate.isNotEmpty;
        return Stack(
          children: [
            Container(
              key: highlighted ? ValueKey('logic-bin-hint-${bin.label}') : null,
              width: 200,
              height: 180,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: hovering ? const Color(0xFFFFF3E0) : Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: highlighted
                      ? const Color(0xFFFF9800)
                      : (hovering
                          ? const Color(0xFFFFB74D)
                          : const Color(0xFFBDBDBD)),
                  width: highlighted || hovering ? 4 : 2,
                ),
                boxShadow: const [
                  BoxShadow(
                      color: Color(0x22000000),
                      blurRadius: 8,
                      offset: Offset(0, 4)),
                ],
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (bin.url != null) ...[
                        CardImage(url: bin.url, label: bin.label, size: 48),
                        const SizedBox(width: 6),
                      ],
                      Flexible(
                        child: Text(
                          bin.label,
                          style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.w600),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: SizedBox(
                          width: 176,
                          child: Wrap(
                            spacing: 4,
                            runSpacing: 4,
                            alignment: WrapAlignment.center,
                            runAlignment: WrapAlignment.center,
                            children: [
                              for (final item in placedItems)
                                GestureDetector(
                                  key: ValueKey(
                                      'logic-bin-placed-${item.label}'),
                                  behavior: HitTestBehavior.opaque,
                                  // 点击已放入筐的物品取回卡池：若放满提交被引擎
                                  // 2 秒防抖拒绝（无 verdict），可借此重试避免卡死。
                                  onTap: verdict == null
                                      ? () => setState(
                                          () => _placed.remove(item.label))
                                      : null,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 6, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF5F5F5),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      item.label,
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (badge != null)
              Positioned.fill(child: VerdictBadge(kind: badge)),
          ],
        );
      },
    );
  }
}

/// 物品卡（84×100）：拖拽 feedback 时加阴影。
class _ItemCard extends StatelessWidget {
  const _ItemCard({required this.card, this.dragging = false});

  final CardInfo card;
  final bool dragging;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 84,
      height: 100,
      decoration: BoxDecoration(
        color: dragging ? Colors.white : const Color(0xFFF5F5F5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF90CAF9), width: 2),
        boxShadow: dragging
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
          CardImage(url: card.url, label: card.label, size: 52),
          const SizedBox(height: 4),
          Text(
            card.label,
            style: const TextStyle(fontSize: 14),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
