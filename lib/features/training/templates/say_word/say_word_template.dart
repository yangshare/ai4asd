import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/speech/prompt_level.dart';
import '../../../../core/ui/placeholder_image.dart';
import '../../engine/answer_payload.dart';
import '../../engine/round_callbacks.dart';
import '../../widgets/verdict_badge.dart';

/// 认一认模板（规格 §5.1）：一张大图卡 + 家长判定条。
///
/// 判定（家长点按，对应 ManualSpeechJudge 形态）：
/// - P 说对了（无提示）→ PromptAnswer(P)
/// - E 提示后说对 → 先「给提示」高亮 + 示范音，再记 E
/// - F 没说 → 记 F 并跳过该词（引擎直接下一题）
class SayWordTemplate extends RoundTemplate {
  const SayWordTemplate({this.onHint, this.showQuestion = true});

  /// 「给提示」附加动作（示范音播放等）；引擎侧高亮由 requestHint 负责。
  final VoidCallback? onHint;

  /// 是否显示题干（如「这是什么？」）；独立练习中可关闭。
  final bool showQuestion;

  @override
  String get id => 'sayWord';

  @override
  Widget build(BuildContext context, RoundTemplateArgs args) =>
      _SayWordView(args: args, onHint: onHint, showQuestion: showQuestion);
}

class _SayWordView extends StatefulWidget {
  const _SayWordView({
    required this.args,
    this.onHint,
    this.showQuestion = true,
  });

  final RoundTemplateArgs args;
  final VoidCallback? onHint;
  final bool showQuestion;

  @override
  State<_SayWordView> createState() => _SayWordViewState();
}

class _SayWordViewState extends State<_SayWordView> {
  /// 家长判定条去抖锁：有效判定后 300ms 内忽略后续点按（规格 §12）。
  ///
  /// 用 Timer 而非墙钟时间戳，保证 widget 测试的 `pump(duration)` 能推进
  /// 冷却窗口（`DateTime.now()` 不受测试假时钟控制）。
  Timer? _judgeCooldown;

  @override
  void dispose() {
    _judgeCooldown?.cancel();
    super.dispose();
  }

  void _judge(PromptLevel level) {
    // 家长判定条 300ms 去抖（规格 §12）。
    if (_judgeCooldown != null) return;
    _judgeCooldown = Timer(const Duration(milliseconds: 300), () {
      _judgeCooldown = null;
    });
    widget.args.engine.submitAnswer(PromptAnswer(level));
  }

  void _hint() {
    widget.args.engine.requestHint();
    widget.onHint?.call();
  }

  @override
  Widget build(BuildContext context) {
    final args = widget.args;
    final round = args.round;
    final card = round.questionCards.isNotEmpty ? round.questionCards.first : null;
    final name = card?.label ?? round.answerString ?? '';
    final hinted = args.hintVisible;
    final verdict = args.verdict;

    return Column(
      children: [
        const SizedBox(height: 8),
        if (widget.showQuestion)
          Text(
            round.questionString,
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
          ),
        Expanded(
          child: Center(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final size = math.min(
                      constraints.maxWidth,
                      constraints.maxHeight,
                    ) *
                    0.72;
                return Stack(
                  key: const ValueKey('say-word-card'),
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: hinted
                              ? const Color(0xFFFF9800)
                              : const Color(0xFFE0E0E0),
                          width: hinted ? 6 : 2,
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x1A000000),
                            blurRadius: 10,
                            offset: Offset(0, 5),
                          ),
                        ],
                      ),
                      child: CardImage(
                        url: card?.url,
                        label: name,
                        size: size,
                      ),
                    ),
                    if (verdict != null)
                      Positioned.fill(child: VerdictBadge(kind: verdict)),
                  ],
                );
              },
            ),
          ),
        ),
        if (hinted)
          const Padding(
            padding: EdgeInsets.only(bottom: 4),
            child: Text(
              '看这张，听妈妈说：',
              style: TextStyle(fontSize: 18, color: Color(0xFFFF6F00)),
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          child: Row(
            children: [
              OutlinedButton.icon(
                onPressed: _hint,
                icon: const Icon(Icons.lightbulb_outline),
                label: const Text('给提示'),
              ),
              const SizedBox(width: 12),
              Text(
                '家长看：$name',
                style: const TextStyle(
                  fontSize: 16,
                  color: Color(0xFF9E9E9E),
                ),
              ),
              const Spacer(),
              FilledButton(
                onPressed: () => _judge(PromptLevel.p),
                child: const Text('说对了'),
              ),
              const SizedBox(width: 12),
              FilledButton(
                onPressed: () => _judge(PromptLevel.e),
                child: const Text('提示后说对'),
              ),
              const SizedBox(width: 12),
              OutlinedButton(
                onPressed: () => _judge(PromptLevel.f),
                child: const Text('没说'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
