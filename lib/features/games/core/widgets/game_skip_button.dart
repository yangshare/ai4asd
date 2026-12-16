import 'package:material_ui/material_ui.dart';

import 'game_pressable.dart';

/// Demo 右上角胶囊「跳过」按钮（180×120，与返回按钮等高）。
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
        height: 120,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0xE0FFFFFF),
          borderRadius: BorderRadius.circular(60),
          boxShadow: const [
            BoxShadow(
              color: Color(0x33000000),
              blurRadius: 12,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 40,
            fontWeight: FontWeight.bold,
            color: Color(0xFF6D6D6D),
          ),
        ),
      ),
    );
  }
}
