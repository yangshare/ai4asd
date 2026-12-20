import 'package:material_ui/material_ui.dart';

import '../../../../content/models/card_info.dart';
import '../../../../content/models/training_round.dart';
import '../../../../core/ui/placeholder_image.dart';
import '../../engine/answer_payload.dart';
import '../../engine/judging.dart';
import '../../engine/round_callbacks.dart';
import '../../widgets/verdict_badge.dart';

/// 逻辑思维新题型：排一排（logicOrder）。
///
/// 交互：上部一行 N 个空槽（按位置 1..N），下部乱序卡池
/// （`round.questionCards`，`extra['answerSequence']` = 正确 label 顺序）。
/// 点卡自动填入最左空槽，或把卡拖到指定空槽；点击已填槽取回卡池。
/// 槽全部填满后提交 [SequenceAnswer] 由引擎判定。
class LogicOrderTemplate extends RoundTemplate {
  const LogicOrderTemplate();

  @override
  String get id => 'logicOrder';

  @override
  Widget build(BuildContext context, RoundTemplateArgs args) =>
      _LogicOrderView(args: args);
}

/// 正确顺序：`round.extra['answerSequence']`（宽松解析为 `List<String>`）。
List<String> _answerSequenceOf(TrainingRound round) {
  final raw = round.extra['answerSequence'];
  if (raw is List) return raw.map((e) => e.toString()).toList();
  return const [];
}

class _LogicOrderView extends StatefulWidget {
  const _LogicOrderView({required this.args});

  final RoundTemplateArgs args;

  @override
  State<_LogicOrderView> createState() => _LogicOrderViewState();
}

class _LogicOrderViewState extends State<_LogicOrderView> {
  /// 各槽位当前放置的卡（null = 空槽），长度 = questionCards.length。
  late List<CardInfo?> _slots;

  @override
  void initState() {
    super.initState();
    _resetSlots();
  }

  @override
  void didUpdateWidget(covariant _LogicOrderView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.args.round, widget.args.round)) {
      _resetSlots(); // 回合切换清空，防止旧摆放串到新回合。
    } else if (oldWidget.args.verdict != null &&
        widget.args.verdict == null) {
      _resetSlots(); // 解锁（反馈窗口结束）清空重来。
    }
  }

  void _resetSlots() {
    _slots = List<CardInfo?>.filled(
        widget.args.round.questionCards.length, null);
  }

  /// 把 [card] 放入 [index]（仅空槽、非反馈窗口）。
  void _place(CardInfo card, int index) {
    if (widget.args.verdict != null) return;
    if (index < 0 || index >= _slots.length) return;
    if (_slots[index] != null) return;
    if (_slots.contains(card)) return; // 同一张卡不可重复入槽。
    setState(() => _slots[index] = card);
    _submitIfFull();
  }

  /// 点击卡池中的卡：自动填入最左空槽。
  void _placeAuto(CardInfo card) {
    final index = _slots.indexOf(null);
    if (index < 0) return;
    _place(card, index);
  }

  /// 点击已填槽：取出该卡回卡池（防抖拒绝后可借此重新摆放重试）。
  void _removeAt(int index) {
    if (widget.args.verdict != null) return;
    if (index < 0 || index >= _slots.length) return;
    if (_slots[index] == null) return;
    setState(() => _slots[index] = null);
  }

  /// 槽全部填满 → 提交 [SequenceAnswer]。
  void _submitIfFull() {
    final round = widget.args.round;
    if (_slots.isEmpty || _slots.any((c) => c == null)) return;
    widget.args.engine.submitAnswer(SequenceAnswer(
      orderedIndexes: [
        for (final c in _slots) round.questionCards.indexOf(c!),
      ],
      orderedLabels: [for (final c in _slots) c!.label],
    ));
  }

  @override
  Widget build(BuildContext context) {
    final round = widget.args.round;
    final verdict = widget.args.verdict;
    final pool = [
      for (final card in round.questionCards)
        if (!_slots.contains(card)) card,
    ];
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          // 槽区一行 N 个；FittedBox 适配横屏平板/小视口的受限宽高。
          Expanded(
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < _slots.length; i++) ...[
                      if (i > 0) const SizedBox(width: 12),
                      _buildSlot(i, verdict),
                    ],
                  ],
                ),
              ),
            ),
          ),
          // 乱序卡池（未入槽的卡）。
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
                        for (final card in pool) _buildPoolItem(card, verdict),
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

  CardInfo? _hintCardFor(int i) {
    final round = widget.args.round;
    if (!widget.args.hintVisible || _slots[i] != null) return null;
    final sequence = _answerSequenceOf(round);
    if (i >= sequence.length) return null;
    for (final c in round.questionCards) {
      if (c.label == sequence[i]) return c;
    }
    return null;
  }

  Widget _buildSlot(int i, VerdictKind? verdict) {
    final card = _slots[i];
    final hintCard = _hintCardFor(i);
    final hasHint = hintCard != null;
    return GestureDetector(
      key: ValueKey('logic-slot-$i'),
      behavior: HitTestBehavior.opaque,
      // 点击已填槽取出回池：若槽满提交被引擎防抖拒绝，可借此重试。
      onTap: card != null && verdict == null ? () => _removeAt(i) : null,
      child: DragTarget<CardInfo>(
        onWillAcceptWithDetails: (details) =>
            verdict == null &&
            _slots[i] == null &&
            !_slots.contains(details.data),
        onAcceptWithDetails: (details) => _place(details.data, i),
        builder: (context, candidate, rejected) {
          final hovering = candidate.isNotEmpty;
          return Stack(
            children: [
              Container(
                width: 100,
                height: 112,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: card != null
                      ? Colors.white
                      : (hovering
                          ? const Color(0xFFFFF3E0)
                          : const Color(0xFFFAFAFA)),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: card != null
                        ? const Color(0xFF90CAF9)
                        : (hasHint
                            ? const Color(0xFFFF9800)
                            : (hovering
                                ? const Color(0xFFFFB74D)
                                : const Color(0xFFBDBDBD))),
                    width: hasHint || hovering ? 4 : 2,
                  ),
                ),
                child: Center(
                  child: card != null
                      ? FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              CardImage(
                                url: card.url,
                                label: card.label,
                                size: 52,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                card.label,
                                style: const TextStyle(fontSize: 14),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        )
                      : hasHint
                          ? Container(
                              key: ValueKey('logic-slot-hint-$i'),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    CardImage(
                                      url: hintCard.url,
                                      label: hintCard.label,
                                      size: 52,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      hintCard.label,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Color(0xFFFB8C00),
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : Text(
                              '${i + 1}',
                              style: const TextStyle(
                                fontSize: 32,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFFBDBDBD),
                              ),
                            ),
                ),
              ),
              if (card != null &&
                  verdict != null &&
                  verdict != VerdictKind.skipped)
                Positioned.fill(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: VerdictBadge(kind: verdict),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildPoolItem(CardInfo card, VerdictKind? verdict) {
    return GestureDetector(
      key: ValueKey('logic-item-${card.label}'),
      onTap: verdict == null ? () => _placeAuto(card) : null,
      child: Draggable<CardInfo>(
        data: card,
        maxSimultaneousDrags: verdict == null ? 1 : 0,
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
    );
  }
}

/// 卡池中的卡（84×100）：拖拽 feedback 时加阴影。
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
