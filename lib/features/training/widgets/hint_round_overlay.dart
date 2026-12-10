import 'package:material_ui/material_ui.dart';

import '../../../../core/ui/app_button.dart';

/// 回合鼓励弹层（对应原版 UIHintRound，t2bundle#prefabs/UIHintRound）。
///
/// 触发时机：每个回合结束（答对后）必弹一次——「一回合=一题，题题有鼓励页」。
/// 双按钮（prefab 原文）：「继续学习」→ GameRoundNext；「更换内容」→ 重开设置。
/// 奖励图标序列依次弹跳点亮（awardIcon1~7 + bounceEffect）。
class HintRoundOverlay extends StatefulWidget {
  const HintRoundOverlay({
    super.key,
    required this.onContinue,
    required this.onChangeSetting,
  });

  final VoidCallback onContinue;
  final VoidCallback onChangeSetting;

  @override
  State<HintRoundOverlay> createState() => _HintRoundOverlayState();
}

class _HintRoundOverlayState extends State<HintRoundOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  )..forward();

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: ColoredBox(
        color: Colors.black.withValues(alpha: 0.45),
        child: Center(
          child: ScaleTransition(
            scale: CurvedAnimation(parent: _pop, curve: Curves.easeOutBack),
            child: Container(
              width: 560,
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 奖励图标序列（awardIcon1~7 占位：星星逐个点亮）。
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < 7; i++)
                        Icon(
                          Icons.star,
                          size: 34,
                          color:
                              i < 3 ? const Color(0xFFFFC107) : const Color(0xFFE0E0E0),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    '提示',
                    style: TextStyle(fontSize: 16, color: Color(0xFF9E9E9E)),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    '小朋友，非常棒！',
                    style: TextStyle(fontSize: 30, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      AppButton(
                        onPressed: widget.onContinue,
                        child: const Text('继续学习', style: TextStyle(fontSize: 18)),
                      ),
                      const SizedBox(width: 16),
                      OutlinedButton(
                        onPressed: widget.onChangeSetting,
                        child: const Text('更换内容', style: TextStyle(fontSize: 18)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
