import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../content/models/card_info.dart';
import '../../../../core/audio/audio_assets.dart';
import '../../../../core/ui/placeholder_image.dart';
import '../../engine/answer_payload.dart';
import '../../engine/judging.dart';
import '../../engine/round_callbacks.dart';
import '../../widgets/verdict_badge.dart';

/// 模板2：拖拽配对（全 App 最主流题型——16 个场景含 dragCard，
/// 覆盖 G201~G212/G403/G404/G602/G606/G702~G716 等）。
///
/// 交互（情报 05 §8.2 / §4.1）：把 dragCard 拖到 destCard 目标区 →
/// 落点区域判定 → 全组配齐才 Check → 回合末清册（dispose 清理）。
class DragDropTemplate extends RoundTemplate {
  const DragDropTemplate();

  @override
  String get id => 'dragDrop';

  @override
  Widget build(BuildContext context, RoundTemplateArgs args) =>
      _DragDropView(args: args);
}

class _DragDropView extends ConsumerStatefulWidget {
  const _DragDropView({required this.args});

  final RoundTemplateArgs args;

  @override
  ConsumerState<_DragDropView> createState() => _DragDropViewState();
}

class _DragDropViewState extends ConsumerState<_DragDropView> {
  /// 已放置：目标 label → 拖动卡（吸附展示）。
  final Map<String, CardInfo> _placed = {};

  /// 拖拽代理池中的剩余拖卡（放置后移除 = 原版原卡隐藏）。
  late List<CardInfo> _pool;

  @override
  void initState() {
    super.initState();
    _pool = [...widget.args.round.questionCards];
  }

  @override
  void didUpdateWidget(covariant _DragDropView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 引擎切到下一回合（或再练一次）时重建同一槽位的 State：
    // 必须清空上一回合的吸附/拖卡池，否则新回合无拖卡可拖。
    if (!identical(oldWidget.args.round, widget.args.round)) {
      _placed.clear();
      _pool = [...widget.args.round.questionCards];
    }
  }

  void _onAccept(CardInfo dragged, CardInfo target) {
    setState(() {
      _placed[target.label] = dragged;
      _pool.removeWhere((c) => identical(c, dragged) || c.label == dragged.label);
    });
    // 全组配齐才 Check（DRAG_CARD_COUNT 全配齐，情报 05 §8.2）。
    if (_placed.length == widget.args.round.destCards.length) {
      final placements = _placed.entries
          .map((e) => DropPlacement(dragged: e.value,
              target: CardInfo(label: e.key, isCorrect: true)))
          .toList();
      widget.args.engine.submitAnswer(DropAnswer(placements));
    }
  }

  @override
  Widget build(BuildContext context) {
    final round = widget.args.round;
    final verdict = widget.args.verdict;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          // 目标区（destCard 篮子行）。
          Expanded(
            flex: 3,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (final dest in round.destCards)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: _DropZone(
                        key: ValueKey('drop-zone-${dest.label}'),
                        dest: dest,
                        placed: _placed[dest.label],
                        highlighted: widget.args.hintVisible &&
                            !_placed.containsKey(dest.label),
                        showCorrect: verdict == VerdictKind.correct &&
                            _placed.containsKey(dest.label),
                        onAccept: (dragged) => _onAccept(dragged, dest),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          // 拖卡池。
          Expanded(
            flex: 2,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (final card in _pool)
                  Flexible(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Draggable<CardInfo>(
                        data: card,
                        feedback: _DragCard(card: card, dragging: true),
                        childWhenDragging: Opacity(
                          opacity: 0.35,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: _DragCard(card: card),
                          ),
                        ),
                        onDragStarted: () {
                          try {
                            ref
                                .read(audioServiceProvider)
                                .playClick(AudioAssets.click);
                          } catch (_) {
                            // audioServiceProvider 未注入（单测环境）：静默。
                          }
                        },
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: _DragCard(card: card),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DropZone extends StatelessWidget {
  const _DropZone({
    super.key,
    required this.dest,
    required this.placed,
    required this.highlighted,
    required this.showCorrect,
    required this.onAccept,
  });

  final CardInfo dest;
  final CardInfo? placed;
  final bool highlighted;

  /// 判对反馈：仅本目标区已配对且整组判对时为 true（叠加 ✓）。
  final bool showCorrect;
  final ValueChanged<CardInfo> onAccept;

  @override
  Widget build(BuildContext context) {
    final hasPlaced = placed != null;
    return DragTarget<CardInfo>(
      // 只接受 label 相同的拖卡：放错不吸附，避免一次误放占满目标后无法纠正。
      onWillAcceptWithDetails: (details) =>
          !hasPlaced && details.data.label == dest.label,
      onAcceptWithDetails: (details) => onAccept(details.data),
      builder: (ctx, candidate, rejected) {
        return Stack(
          children: [
            Container(
              height: 230,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: candidate.isNotEmpty
                    ? const Color(0xFFFFF3E0)
                    : Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: highlighted
                      ? const Color(0xFFFF9800)
                      : (candidate.isNotEmpty
                          ? const Color(0xFFFFB74D)
                          : const Color(0xFFBDBDBD)),
                  width: highlighted || candidate.isNotEmpty ? 4 : 2,
                ),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: hasPlaced
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          CardImage(
                              url: placed!.url,
                              label: placed!.label,
                              size: 120),
                          const SizedBox(height: 6),
                          Text(placed!.label,
                              style: const TextStyle(fontSize: 18)),
                        ],
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          // 目标卡带图时显示目标图片，支持非阅读儿童做图图配对；
                          // 无图（旧数据）保持篮子图标 + 文字。
                          if (dest.url != null)
                            CardImage(
                                url: dest.url, label: dest.label, size: 100)
                          else
                            const Icon(Icons.shopping_basket,
                                size: 64, color: Color(0xFFBDBDBD)),
                          const SizedBox(height: 6),
                          Text(dest.label,
                              style: const TextStyle(
                                  fontSize: 18, color: Color(0xFF757575))),
                        ],
                      ),
              ),
            ),
            if (showCorrect)
              const Positioned.fill(
                child: VerdictBadge(kind: VerdictKind.correct),
              ),
          ],
        );
      },
    );
  }
}

class _DragCard extends StatelessWidget {
  const _DragCard({required this.card, this.dragging = false});

  final CardInfo card;
  final bool dragging;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 170,
      height: 170,
      decoration: BoxDecoration(
        color: dragging ? Colors.white : const Color(0xFFF5F5F5),
        borderRadius: BorderRadius.circular(14),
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
          CardImage(url: card.url, label: card.label, size: 100),
          const SizedBox(height: 6),
          Text(card.label, style: const TextStyle(fontSize: 18)),
        ],
      ),
    );
  }
}
