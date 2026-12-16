import 'package:material_ui/material_ui.dart';

import 'game_pressable.dart';

/// Demo 左上角小号「跳过」按钮。
class GameSkipButton extends StatelessWidget {
  const GameSkipButton({super.key, required this.onTap, this.label = '跳过'});

  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) {
    return GamePressable(
      onTap: onTap,
      child: Container(
        width: 180,
        height: 80,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(40),
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.bold,
            color: Color(0xFF5D4037),
          ),
        ),
      ),
    );
  }
}
