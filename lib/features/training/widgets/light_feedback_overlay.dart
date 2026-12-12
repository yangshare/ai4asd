import 'package:material_ui/material_ui.dart';

/// 轻反馈（规格 §5.4）：星星 + 「真棒」，不弹按钮、不打断节奏。
/// 显示时长由引擎的 lightFeedbackWindow 控制，本组件无计时器。
class LightFeedbackOverlay extends StatelessWidget {
  const LightFeedbackOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Center(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.6, end: 1),
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutBack,
          builder: (context, scale, child) =>
              Transform.scale(scale: scale, child: child),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x22000000),
                  blurRadius: 12,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.star, size: 48, color: Color(0xFFFFC107)),
                Icon(Icons.star, size: 56, color: Color(0xFFFFC107)),
                Icon(Icons.star, size: 48, color: Color(0xFFFFC107)),
                SizedBox(width: 12),
                Text(
                  '真棒！',
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF5D4037),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
