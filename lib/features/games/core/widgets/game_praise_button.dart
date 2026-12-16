import 'package:material_ui/material_ui.dart';

import 'game_pressable.dart';

/// 成人风格确认按钮：「答对了」/「继续」/「听到啦」。
class GamePraiseButton extends StatelessWidget {
  const GamePraiseButton({
    super.key,
    required this.onTap,
    this.label = '答对了',
    this.pulse = false,
    this.width = 360,
    this.height = 140,
  });

  final VoidCallback onTap;
  final String label;
  final bool pulse;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return GamePressable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 500),
        width: width,
        height: height,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: pulse ? const Color(0xFFFFC107) : const Color(0xFF2E7D32),
          borderRadius: BorderRadius.circular(36),
          border: Border.all(color: Colors.white70, width: 6),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.35),
              blurRadius: pulse ? 36 : 16,
              spreadRadius: pulse ? 6 : 0,
            ),
          ],
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 52,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}
