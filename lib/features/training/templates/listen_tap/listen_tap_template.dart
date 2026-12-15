import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../content/models/card_info.dart';
import '../../../../core/audio/audio_assets.dart';
import '../../../../core/ui/placeholder_image.dart';
import '../../engine/answer_payload.dart';
import '../../engine/judging.dart';
import '../../engine/round_callbacks.dart';
import '../../widgets/verdict_badge.dart';

/// 模板3：听音点图（G6xx 听觉训练主体——播声音→选对应图）。
///
/// 交互（情报 05 §8.8）：播声音（categoryAudio/questionAudio）→
/// 点卡比对 answerString；音频常多段拼接 + 防叠音。
class ListenTapTemplate extends RoundTemplate {
  const ListenTapTemplate();

  @override
  String get id => 'listenTap';

  @override
  Widget build(BuildContext context, RoundTemplateArgs args) =>
      _ListenTapView(args: args);
}

class _ListenTapView extends ConsumerStatefulWidget {
  const _ListenTapView({required this.args});

  final RoundTemplateArgs args;

  @override
  ConsumerState<_ListenTapView> createState() => _ListenTapViewState();
}

class _ListenTapViewState extends ConsumerState<_ListenTapView> {
  /// 本次点击的卡片：用于把 ✓/✗ 锚定在被点卡上。
  CardInfo? _picked;

  @override
  void didUpdateWidget(covariant _ListenTapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.args.round, widget.args.round)) {
      _picked = null; // 回合切换清空，防止旧点击串到新回合。
    }
  }

  /// 手动重播题干音（「再听一遍」按钮）。
  ///
  /// 进入回合的题干音统一由引擎播放（规格 §5.6）；模板不再自动播，
  /// 否则补练的 listenTap 回合会连续播两遍。
  void _play() {
    final round = widget.args.round;
    try {
      final audio = ref.read(audioServiceProvider);
      final audios = round.questionAudios.isNotEmpty
          ? round.questionAudios
          : [
              if (round.categoryAudio != null) round.categoryAudio!,
            ];
      audio.playQuestion(audios);
    } catch (_) {
      // 未注入音频服务：静默。
    }
  }

  void _onTap(CardInfo card) {
    // 防抖唯一由引擎负责（同 tapSelect：模板预取会与引擎二次取锁互斥）。
    // 反馈窗口内不更新 _picked：图标不随连点漂移。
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
          // 重播按钮（🔊，听音训练核心交互）。
          OutlinedButton.icon(
            onPressed: _play,
            icon: const Icon(Icons.volume_up, size: 32),
            label: const Text('再听一遍', style: TextStyle(fontSize: 18)),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                child: Wrap(
                  spacing: 20,
                  runSpacing: 20,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final card in round.questionCards)
                      _ListenCard(
                        key: ValueKey('listen-card-${card.label}'),
                        card: card,
                        highlighted:
                            widget.args.hintVisible && card.isCorrect,
                        badge: verdict != null && card.label == _picked?.label
                            ? verdict
                            : null,
                        onTap: () => _onTap(card),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ListenCard extends StatelessWidget {
  const _ListenCard({
    super.key,
    required this.card,
    required this.highlighted,
    required this.badge,
    required this.onTap,
  });

  final CardInfo card;
  final bool highlighted;

  /// 非空时在卡片内叠加 ✓/✗（不改变卡片尺寸）。
  final VerdictKind? badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final badge = this.badge;
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        children: [
          Container(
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
                    color: Color(0x22000000),
                    blurRadius: 8,
                    offset: Offset(0, 4)),
              ],
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                CardImage(url: card.url, label: card.label, size: 140),
                const SizedBox(height: 8),
                Text(
                  card.label,
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
          if (badge != null)
            Positioned.fill(child: VerdictBadge(kind: badge)),
        ],
      ),
    );
  }
}
