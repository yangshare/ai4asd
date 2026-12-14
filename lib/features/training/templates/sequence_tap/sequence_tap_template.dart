import 'package:material_ui/material_ui.dart';

import '../../../../content/models/card_info.dart';
import '../../../../core/ui/placeholder_image.dart';
import '../../engine/answer_payload.dart';
import '../../engine/round_callbacks.dart';
import '../../widgets/card_order.dart';

/// 模板：两步顺序点选（规格 §6.3）——先点物品卡，再点「妈妈」卡。
///
/// 回合约定：
/// - 候选卡 = 3 张物品卡 + 1 张妈妈卡（label 见 round.extra['momLabel']，
///   默认「妈妈」）；展示顺序按 round.extra['cardOrder'] 还原；
/// - 预期序列在 round.extra['answerSequence']（[物品名, '妈妈']），
///   引擎按 answerType=sequence 逐位比对；
/// - 先点物品卡选中（显示「拿起来了」），再点妈妈卡提交；
///   未选物品就点妈妈 / 选了错物品 → 引擎判错，本模板清空选择，
///   等引擎 700ms 解锁后重来；
/// - hintVisible=true（autoHint / 家长「给提示」）时高亮正确物品卡。
class SequenceTapTemplate extends RoundTemplate {
  const SequenceTapTemplate();

  @override
  String get id => 'sequenceTap';

  @override
  Widget build(BuildContext context, RoundTemplateArgs args) =>
      _SequenceTapView(args: args);
}

class _SequenceTapView extends StatefulWidget {
  const _SequenceTapView({required this.args});

  final RoundTemplateArgs args;

  @override
  State<_SequenceTapView> createState() => _SequenceTapViewState();
}

class _SequenceTapViewState extends State<_SequenceTapView> {
  CardInfo? _picked;

  String get _momLabel =>
      widget.args.round.extra['momLabel']?.toString() ?? '妈妈';

  @override
  void didUpdateWidget(covariant _SequenceTapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 回合切换（含「没说」跳过的 F）：清掉上一回合的选择，防止串回合。
    if (!identical(oldWidget.args.round, widget.args.round)) {
      _picked = null;
    }
  }

  void _onCardTap(CardInfo card) {
    final engine = widget.args.engine;
    if (card.label == _momLabel) {
      // 未选物品就点妈妈 → 单元素序列，交引擎判错。
      final picked = _picked;
      final cards = widget.args.round.questionCards;
      engine.submitAnswer(SequenceAnswer(
        orderedIndexes: [
          if (picked != null) cards.indexOf(picked),
          cards.indexOf(card),
        ],
        orderedLabels: [
          if (picked != null) picked.label,
          _momLabel,
        ],
      ));
      setState(() => _picked = null);
      return;
    }
    setState(() => _picked = card);
  }

  @override
  Widget build(BuildContext context) {
    final args = widget.args;
    final cards = orderedCards(args.round);
    final itemCards = cards.where((c) => c.label != _momLabel).toList();
    CardInfo? found;
    for (final card in cards) {
      if (card.label == _momLabel) {
        found = card;
        break;
      }
    }
    final mom = found;

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: SingleChildScrollView(
          child: Wrap(
            spacing: 20,
            runSpacing: 20,
            alignment: WrapAlignment.center,
            children: [
              for (final card in itemCards)
                _ItemCard(
                  card: card,
                  selected: _picked?.label == card.label,
                  highlighted: args.hintVisible && card.isCorrect,
                  onTap: () => _onCardTap(card),
                ),
              if (mom != null)
                _ItemCard(
                  card: mom,
                  selected: false,
                  highlighted: false,
                  onTap: () => _onCardTap(mom),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({
    required this.card,
    required this.selected,
    required this.highlighted,
    required this.onTap,
  });

  final CardInfo card;
  final bool selected;
  final bool highlighted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final emphasized = selected || highlighted;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 200,
        height: 220,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: emphasized
                ? const Color(0xFFFF9800)
                : const Color(0xFFE0E0E0),
            width: emphasized ? 4 : 2,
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
            if (selected)
              const Text(
                '拿起来了',
                style: TextStyle(fontSize: 14, color: Color(0xFFE65100)),
              )
            else if (highlighted)
              const Icon(Icons.touch_app, size: 20, color: Color(0xFFE65100)),
          ],
        ),
      ),
    );
  }
}
