import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../content/models/card_info.dart';
import '../../../../core/audio/audio_assets.dart';
import '../../../../core/ui/placeholder_image.dart';
import '../../engine/answer_payload.dart';
import '../../engine/round_callbacks.dart';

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
  @override
  void initState() {
    super.initState();
    // 进回合自动播题音（听音辨声入口动作）。
    WidgetsBinding.instance.addPostFrameCallback((_) => _play());
  }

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
    final args = widget.args;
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
                        card: card,
                        highlighted:
                            widget.args.hintVisible && card.isCorrect,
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
    required this.card,
    required this.highlighted,
    required this.onTap,
  });

  final CardInfo card;
  final bool highlighted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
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
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}
